import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

class ExcelParser {
  static Future<List<Map<String, dynamic>>?> parseBudgetExcel() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true, // Need bytes for web support
      );

      if (result != null) {
        Uint8List? bytes = result.files.single.bytes;

        // If not web, bytes might be null, so we read from path
        if (bytes == null && result.files.single.path != null) {
          bytes = await File(result.files.single.path!).readAsBytes();
        }

        if (bytes == null) {
          throw Exception("No se pudo leer el archivo");
        }

        // Usar compute para mover el procesamiento pesado a un hilo en segundo plano (isolate)
        // Esto evita que la interfaz (el círculo de carga) se congele.
        return await compute(_decodeAndParseExcel, bytes);
      }
    } catch (e) {
      if (kDebugMode) {
        print("Error al leer Excel: $e");
      }
      throw Exception("Error procesando el archivo: $e");
    }
    return null;
  }

  /// Expuesto para pruebas unitarias y uso directo con bytes de un archivo `.xlsx`.
  @visibleForTesting
  static List<Map<String, dynamic>> parseExcelBytes(Uint8List bytes) {
    return _decodeAndParseExcel(bytes);
  }

  // Función estática separada para ser ejecutada en un Isolate en segundo plano.
  // Lee directamente los XML internos del .xlsx para obtener siempre el valor
  // calculado cacheado (<v>) de las fórmulas (<f>), evitando que el paquete excel
  // devuelva el texto de la fórmula (ej: "C99+C100+C101" -> 99100101).
  static List<Map<String, dynamic>> _decodeAndParseExcel(Uint8List bytes) {
    final rows = _extractFirstSheetRows(bytes);

    if (rows.isEmpty) {
      throw Exception("El archivo de Excel está vacío");
    }

    // Buscar si existe fila de encabezados en las primeras 15 filas
    int startIndex = 0;
    int colCode = 0;
    int colDesc = 1;
    int colCant = 2;
    int colUnit = 3;
    int colCost = 4;

    final int scanLimit = rows.length < 15 ? rows.length : 15;
    for (int i = 0; i < scanLimit; i++) {
      final headerMap = _detectHeaderRow(rows[i]);
      if (headerMap != null) {
        startIndex = i + 1;
        colCode = headerMap['code'] ?? colCode;
        colDesc = headerMap['desc'] ?? colDesc;
        colCant = headerMap['cant'] ?? colCant;
        colUnit = headerMap['unit'] ?? colUnit;
        colCost = headerMap['cost'] ?? colCost;
        break;
      }
    }

    final List<Map<String, dynamic>> partidas = [];
    Map<String, dynamic>? currentPartida;

    for (int i = startIndex; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;

      String code = _cellToString(row[colCode]);
      String description = _cellToString(row[colDesc]);

      // Si la descripción está vacía pero el código tiene texto largo no numérico
      if (description.isEmpty && code.isNotEmpty && double.tryParse(code) == null) {
        description = code;
        code = '';
      }

      if (description.isEmpty) continue;

      final upperDesc = description.toUpperCase().trim();

      // Detener si llegamos al bloque de totales finales / gastos indirectos
      if (_isFooterStopRow(upperDesc)) {
        break;
      }

      // Omitir filas intermedias de subtotales
      if (_isSubtotalSkipRow(upperDesc)) {
        continue;
      }

      final double cant = _parseDouble(row[colCant]);
      final String unit = _cellToString(row[colUnit]).trim().toUpperCase();
      final double cost = _parseDouble(row[colCost]);

      final bool isMain = _isPartidaPrincipal(
        code,
        description,
        cant,
        unit,
        cost,
      );

      if (isMain) {
        currentPartida = {
          'codigo': code,
          'descripcion': description,
          'subpartidas': <Map<String, dynamic>>[],
        };
        partidas.add(currentPartida);
      } else {
        if (currentPartida == null) {
          currentPartida = {
            'codigo': code.isNotEmpty ? code.split('.').first : '1',
            'descripcion': 'PARTIDA GENERAL',
            'subpartidas': <Map<String, dynamic>>[],
          };
          partidas.add(currentPartida);
        }

        (currentPartida['subpartidas'] as List).add({
          'codigo': code,
          'descripcion': description,
          'unidad': unit.isEmpty ? 'GL' : unit,
          'cantidad': cant,
          'costo_unitario': cost,
        });
      }
    }

    return partidas;
  }

  /// Descomprime el archivo `.xlsx` y extrae todas las filas de la primera hoja visible
  /// como mapas `columnIndex -> value` (preservando `double` exactos de `<v>`).
  static List<Map<int, dynamic>> _extractFirstSheetRows(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw Exception(
        "El archivo no es un Excel (.xlsx) válido. Guarda el archivo en formato .xlsx e inténtalo nuevamente.",
      );
    }

    // Mapa case-insensitive de rutas normalizadas -> ArchiveFile
    final Map<String, ArchiveFile> files = {};
    for (final file in archive.files) {
      if (file.isFile) {
        final normalized = file.name.replaceAll('\\', '/').replaceFirst(
              RegExp(r'^/+'),
              '',
            );
        files[normalized.toLowerCase()] = file;
      }
    }

    // 1. Cargar tabla de strings compartidos (xl/sharedStrings.xml)
    final List<String> sharedStrings = _parseSharedStrings(
      files['xl/sharedstrings.xml'],
    );

    // 2. Localizar la primera hoja visible desde xl/workbook.xml + rels
    final String? sheetPath = _resolveFirstSheetPath(files);
    if (sheetPath == null || !files.containsKey(sheetPath.toLowerCase())) {
      throw Exception("No se encontró ninguna hoja de cálculo en el archivo Excel.");
    }

    final sheetFile = files[sheetPath.toLowerCase()]!;
    final sheetXmlStr = utf8.decode(
      sheetFile.content as List<int>,
      allowMalformed: true,
    );
    final doc = XmlDocument.parse(sheetXmlStr);

    final List<Map<int, dynamic>> parsedRows = [];

    for (final rowEl in doc.findAllElements('row')) {
      final Map<int, dynamic> rowMap = {};
      int lastColIndex = -1;

      for (final cellEl in rowEl.childElements) {
        if (cellEl.localName != 'c') continue;

        final ref = cellEl.getAttribute('r');
        final int colIndex =
            ref != null ? _columnRefToIndex(ref) : (lastColIndex + 1);
        lastColIndex = colIndex;

        final dynamic cellVal = _extractCellValue(cellEl, sharedStrings);
        if (cellVal != null) {
          rowMap[colIndex] = cellVal;
        }
      }

      if (rowMap.isNotEmpty) {
        parsedRows.add(rowMap);
      }
    }

    return parsedRows;
  }

  static List<String> _parseSharedStrings(ArchiveFile? file) {
    if (file == null) return const [];
    final xmlStr = utf8.decode(
      file.content as List<int>,
      allowMalformed: true,
    );
    final doc = XmlDocument.parse(xmlStr);
    final List<String> strings = [];

    for (final si in doc.findAllElements('si')) {
      final buffer = StringBuffer();
      for (final child in si.childElements) {
        if (child.localName == 't') {
          buffer.write(child.innerText);
        } else if (child.localName == 'r') {
          for (final rChild in child.childElements) {
            if (rChild.localName == 't') {
              buffer.write(rChild.innerText);
            }
          }
        }
      }
      strings.add(buffer.toString());
    }
    return strings;
  }

  static String? _resolveFirstSheetPath(Map<String, ArchiveFile> files) {
    final workbookFile = files['xl/workbook.xml'];
    final relsFile = files['xl/_rels/workbook.xml.rels'];

    if (workbookFile != null && relsFile != null) {
      try {
        final wbDoc = XmlDocument.parse(
          utf8.decode(workbookFile.content as List<int>, allowMalformed: true),
        );
        final relsDoc = XmlDocument.parse(
          utf8.decode(relsFile.content as List<int>, allowMalformed: true),
        );

        final Map<String, String> relTargets = {};
        for (final rel in relsDoc.findAllElements('Relationship')) {
          final id = rel.getAttribute('Id');
          final target = rel.getAttribute('Target');
          if (id != null && target != null) {
            relTargets[id] = target;
          }
        }

        XmlElement? chosenSheet;
        for (final sheet in wbDoc.findAllElements('sheet')) {
          final state = (sheet.getAttribute('state') ?? '').toLowerCase();
          if (state != 'hidden' && state != 'veryhidden') {
            chosenSheet = sheet;
            break;
          }
          chosenSheet ??= sheet;
        }

        if (chosenSheet != null) {
          String? relId;
          for (final attr in chosenSheet.attributes) {
            if (attr.localName == 'id') {
              relId = attr.value;
              break;
            }
          }
          if (relId != null && relTargets.containsKey(relId)) {
            String target = relTargets[relId]!.replaceAll('\\', '/');
            if (target.startsWith('/')) {
              target = target.substring(1);
            } else if (!target.toLowerCase().startsWith('xl/')) {
              target = 'xl/$target';
            }
            if (files.containsKey(target.toLowerCase())) {
              return target;
            }
          }
        }
      } catch (_) {
        // Fallback abajo si workbook.xml tiene formato inusual
      }
    }

    if (files.containsKey('xl/worksheets/sheet1.xml')) {
      return 'xl/worksheets/sheet1.xml';
    }

    final sheetKeys = files.keys
        .where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'))
        .toList()
      ..sort();

    return sheetKeys.isNotEmpty ? sheetKeys.first : null;
  }

  /// Extrae el valor real de una celda `<c>`.
  /// Siempre prioriza el valor cacheado `<v>` (resultado calculado por Excel)
  /// y NUNCA convierte referencias de celda de fórmulas `<f>` en números.
  static dynamic _extractCellValue(
    XmlElement cellEl,
    List<String> sharedStrings,
  ) {
    final String? type = cellEl.getAttribute('t');

    XmlElement? vEl;
    XmlElement? isEl;
    for (final child in cellEl.childElements) {
      if (child.localName == 'v') {
        vEl = child;
      } else if (child.localName == 'is') {
        isEl = child;
      }
    }

    switch (type) {
      case 's': // Shared string
        if (vEl == null) return null;
        final idx = int.tryParse(vEl.innerText.trim());
        if (idx != null && idx >= 0 && idx < sharedStrings.length) {
          return sharedStrings[idx];
        }
        return null;

      case 'inlineStr': // Inline string
        if (isEl == null) return null;
        final buffer = StringBuffer();
        for (final child in isEl.childElements) {
          if (child.localName == 't') {
            buffer.write(child.innerText);
          } else if (child.localName == 'r') {
            for (final rChild in child.childElements) {
              if (rChild.localName == 't') {
                buffer.write(rChild.innerText);
              }
            }
          }
        }
        return buffer.toString();

      case 'str': // Fórmula que devolvió texto: <v> tiene el texto calculado
        return vEl?.innerText;

      case 'b': // Booleano
        return vEl?.innerText.trim() == '1';

      case 'e': // Error de Excel (#REF!, #DIV/0!, #VALUE!, #N/A)
        return null;

      case 'n':
      default: // Número o fórmula numérica -> leer SOLO <v> (valor calculado)
        if (vEl == null) return null;
        final raw = vEl.innerText.trim();
        if (raw.isEmpty) return null;
        return double.tryParse(raw) ?? raw;
    }
  }

  static int _columnRefToIndex(String cellRef) {
    int col = 0;
    for (int i = 0; i < cellRef.length; i++) {
      final code = cellRef.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        // A-Z
        col = col * 26 + (code - 64);
      } else if (code >= 97 && code <= 122) {
        // a-z
        col = col * 26 + (code - 96);
      } else {
        break;
      }
    }
    return col > 0 ? col - 1 : 0;
  }

  /// Detecta si una fila corresponde a los encabezados de tabla (`NO`, `PARTIDAS`, `CANT.`, `UD`, `PU`).
  /// Requiere al menos 2 coincidencias de columnas para evitar falsos positivos con filas de datos.
  static Map<String, int>? _detectHeaderRow(Map<int, dynamic> row) {
    int? codeCol;
    int? descCol;
    int? cantCol;
    int? unitCol;
    int? costCol;

    for (final entry in row.entries) {
      final text = _cellToString(entry.value).toUpperCase().trim();
      if (text.isEmpty) continue;

      if (codeCol == null &&
          (text == 'NO' ||
              text == 'NO.' ||
              text == 'N°' ||
              text == 'ITEM' ||
              text == 'ÍTEM' ||
              text == 'CODIGO' ||
              text == 'CÓDIGO' ||
              text == '#')) {
        codeCol = entry.key;
      } else if (descCol == null &&
          (text.contains('PARTIDA') ||
              text.contains('DESCRIPCI') ||
              text.contains('CONCEPTO') ||
              text.contains('DETALLE'))) {
        descCol = entry.key;
      } else if (cantCol == null &&
          (text.startsWith('CANT') || text == 'QTY')) {
        cantCol = entry.key;
      } else if (unitCol == null &&
          (text == 'UD' ||
              text == 'UD.' ||
              text == 'UND' ||
              text == 'UND.' ||
              text.startsWith('UNID'))) {
        unitCol = entry.key;
      } else if (costCol == null &&
          (text == 'PU' ||
              text == 'P.U' ||
              text == 'P.U.' ||
              text == 'P/U' ||
              text.contains('PRECIO') ||
              text.contains('COSTO UNIT'))) {
        costCol = entry.key;
      }
    }

    int matches = 0;
    if (codeCol != null) matches++;
    if (descCol != null) matches++;
    if (cantCol != null) matches++;
    if (unitCol != null) matches++;
    if (costCol != null) matches++;

    if (matches >= 2 && descCol != null) {
      return {
        'code': codeCol ?? (descCol > 0 ? descCol - 1 : 0),
        'desc': descCol,
        'cant': cantCol ?? (descCol + 1),
        'unit': unitCol ?? (descCol + 2),
        'cost': costCol ?? (descCol + 3),
      };
    }
    return null;
  }

  static bool _isFooterStopRow(String upperDesc) {
    return upperDesc.startsWith('TOTAL GASTOS DIRECTOS') ||
        upperDesc.startsWith('GASTOS INDIRECTOS') ||
        upperDesc.startsWith('TOTAL GASTOS INDIRECTOS') ||
        upperDesc.startsWith('TOTAL GENERAL') ||
        upperDesc.startsWith('TOTAL PRESUPUESTO') ||
        upperDesc.startsWith('GRAN TOTAL');
  }

  static bool _isSubtotalSkipRow(String upperDesc) {
    return upperDesc.startsWith('SUBTOTAL') ||
        upperDesc.startsWith('SUB-TOTAL') ||
        upperDesc.startsWith('SUB TOTAL') ||
        upperDesc == 'TOTAL' ||
        upperDesc.startsWith('TOTAL PARTIDA');
  }

  static String _cellToString(dynamic value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is double) {
      if (value == value.truncateToDouble()) {
        return value.toInt().toString();
      }
      return value.toString();
    }
    return value.toString().trim();
  }

  static bool _isPartidaPrincipal(
    String code,
    String desc,
    double cant,
    String unit,
    double cost,
  ) {
    final cleanCode = code.trim();
    final cleanUnit = unit.trim().toUpperCase();

    // Si tiene unidad de medida explícita (M2, M3, ML, UND, PA, GL, KG, etc.)
    // o tiene cantidad > 0 o costo > 0, es una Sub-partida.
    if (cleanUnit.isNotEmpty) {
      return false;
    }

    if (cant != 0 || cost != 0) {
      return false;
    }

    // Si el código tiene decimales significativos (ej: 1.01, 2.05, 13.01, 24.01),
    // es una Sub-partida (tolerando imprecisión flotante de Excel como 24.000000000000004).
    final codeNum = double.tryParse(cleanCode);
    if (codeNum != null && (codeNum - codeNum.roundToDouble()).abs() > 0.0001) {
      return false;
    }

    // Sin unidad, cantidad 0 y costo 0 (y código entero o vacío) -> Partida Principal
    return true;
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;

    if (value is num) {
      return value.toDouble();
    }

    String str = _cellToString(value);
    if (str.isEmpty) return 0.0;

    // Intento directo para números estándar o notación científica (ej: 322.752, 1.5E-4)
    final direct = double.tryParse(str);
    if (direct != null) return direct;

    // Limpiar símbolos de moneda y espacios. Dejar dígitos, comas, puntos y signo menos
    str = str.replaceAll(RegExp(r'[^\d.,\-]'), '');
    if (str.isEmpty) return 0.0;

    // Detección inteligente de formato decimal y separadores de miles:
    if (str.contains('.') && str.contains(',')) {
      int lastDot = str.lastIndexOf('.');
      int lastComma = str.lastIndexOf(',');
      if (lastComma > lastDot) {
        // Formato español: 1.234.567,89 -> remover puntos, cambiar coma por punto
        str = str.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // Formato inglés: 1,234,567.89 -> remover comas
        str = str.replaceAll(',', '');
      }
    } else if (str.contains(',')) {
      // Solo tiene comas:
      var parts = str.split(',');
      if (parts.length == 2 && parts[1].length != 3) {
        // Es coma decimal (ej. 2,50 o 2,0999999) -> reemplazar por punto
        str = str.replaceAll(',', '.');
      } else {
        // Es separador de miles (ej. 1,000 o 1,000,000) -> remover comas
        str = str.replaceAll(',', '');
      }
    }

    return double.tryParse(str) ?? 0.0;
  }
}
