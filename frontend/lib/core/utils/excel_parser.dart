import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';

class ExcelParser {
  static Future<List<Map<String, dynamic>>?> parseBudgetExcel() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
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

  // Función estática separada para ser ejecutada en un Isolate en segundo plano
  static List<Map<String, dynamic>> _decodeAndParseExcel(Uint8List bytes) {
    var excel = Excel.decodeBytes(bytes);

    // Get the first sheet
    var table = excel.tables[excel.tables.keys.first];

    if (table == null || table.rows.isEmpty) {
      throw Exception("El archivo de Excel está vacío");
    }

    // Validar que tenga al menos 2 columnas
    if (table.rows.first.length < 2) {
      throw Exception(
        "El archivo no tiene el formato correcto (Se esperan al menos 2 columnas).",
      );
    }

    List<Map<String, dynamic>> partidas = [];
    Map<String, dynamic>? currentPartida;

    // Detectar si la fila 0 contiene encabezados ("NO", "PARTIDA"...) o si ya contiene datos (ej. "1", "PRELIMINARES")
    int startIndex = 0;
    if (_isHeaderRow(table.rows.first)) {
      startIndex = 1;
    }

    // Iterar todas las filas de datos
    for (int i = startIndex; i < table.rows.length; i++) {
      var row = table.rows[i];

      if (row.isEmpty) continue;

      String code = row.isNotEmpty ? _cellToString(row[0]?.value) : '';
      String description = row.length > 1 ? _cellToString(row[1]?.value) : '';

      // Si la descripción está vacía pero el código tiene texto, usar código como descripción
      if (description.isEmpty && code.isNotEmpty) {
        description = code;
        code = '';
      }

      if (description.isEmpty) continue; // Fila vacía sin descripción

      var cantValue = row.length > 2 ? row[2]?.value : null;
      double cant = _parseDouble(cantValue);

      var unitValue = row.length > 3 ? row[3]?.value : '';
      String unit = _cellToString(unitValue).trim().toUpperCase();

      var costValue = row.length > 4 ? row[4]?.value : null;
      double cost = _parseDouble(costValue);

      // Evaluar con precisión si es una Partida Principal o una Sub-partida
      bool isMain = _isPartidaPrincipal(code, description, cant, unit, cost);

      if (isMain) {
        currentPartida = {
          'codigo': code,
          'descripcion': description,
          'subpartidas': <Map<String, dynamic>>[],
        };
        partidas.add(currentPartida);
      } else {
        // Es una subpartida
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

  static String _cellToString(dynamic value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is TextCellValue) return value.value.toString().trim();
    if (value is IntCellValue) return value.value.toString();
    if (value is DoubleCellValue) return value.value.toString();
    if (value is FormulaCellValue) return value.formula.trim();
    return value.toString().trim();
  }

  static bool _isHeaderRow(List<dynamic> row) {
    if (row.isEmpty) return false;
    final first = _cellToString(row[0]?.value).toUpperCase();
    final second = row.length > 1
        ? _cellToString(row[1]?.value).toUpperCase()
        : '';
    if (first.contains('NO') ||
        first.contains('ITEM') ||
        first.contains('CÓDIGO') ||
        first.contains('CODIGO')) {
      return true;
    }
    if (second.contains('PARTIDA') ||
        second.contains('DESCRIPCI') ||
        second.contains('CONCEPTO')) {
      return true;
    }
    return false;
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

    // Si tiene una unidad de medida constructiva explícita (M2, M3, ML, UND, PA, KG)
    // y tiene precio unitario > 0, es DEFINITIVAMENTE una Sub-partida (incluso con cantidad 0).
    if (cleanUnit.isNotEmpty && cleanUnit != 'GL' && cost > 0) {
      return false;
    }

    // Si cantidad y costo son 0, y no tiene unidad definida (o es GL sin costo):
    if (cant == 0 && cost == 0 && (cleanUnit.isEmpty || cleanUnit == 'GL')) {
      return true;
    }

    // Código jerárquico entero de Partida Principal (ej: "1", "2", "25", "1.0", "1.00"):
    final codeNum = double.tryParse(cleanCode);
    if (codeNum != null &&
        codeNum == codeNum.truncateToDouble() &&
        (cant == 0 || cost == 0)) {
      return true;
    }

    return false;
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;

    if (value is num) {
      return value.toDouble();
    }

    if (value is IntCellValue) {
      return value.value.toDouble();
    }

    if (value is DoubleCellValue) {
      return value.value;
    }

    String str = _cellToString(value);
    if (str.isEmpty) return 0.0;

    // Limpiar símbolos de moneda, espacios y letras. Dejar dígitos, comas, puntos y signo menos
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
