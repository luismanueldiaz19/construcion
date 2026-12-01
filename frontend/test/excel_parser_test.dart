import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:construccion_erp/core/utils/excel_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _buildMockXlsx({
  required List<String> sharedStrings,
  required String sheetXml,
}) {
  final archive = Archive();

  const workbookXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
          xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="HojaOculta" sheetId="1" state="hidden" r:id="rIdHidden"/>
    <sheet name="Presupuesto" sheetId="2" r:id="rId1"/>
  </sheets>
</workbook>''';

  const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rIdHidden" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>''';

  final ssBuffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..writeln(
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="${sharedStrings.length}" uniqueCount="${sharedStrings.length}">',
    );
  for (final s in sharedStrings) {
    final escaped = s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    ssBuffer.writeln('  <si><t>$escaped</t></si>');
  }
  ssBuffer.writeln('</sst>');

  void addFile(String name, String content) {
    final data = utf8.encode(content);
    archive.addFile(ArchiveFile(name, data.length, data));
  }

  addFile('xl/workbook.xml', workbookXml);
  addFile('xl/_rels/workbook.xml.rels', relsXml);
  addFile('xl/sharedStrings.xml', ssBuffer.toString());
  addFile('xl/worksheets/sheet1.xml', sheetXml);

  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  test(
    'Lee valores cacheados (<v>) de fórmulas Excel (<f>) en lugar de concatenar referencias de celda',
    () {
      final sharedStrings = [
        'PINTURA', // 0
        'Pintura Acrilica interior y exterior en paredes y techos', // 1
        'M2', // 2
        'MISCELANEOS', // 3
        'Fino de techo y antepechos', // 4
        'HORMIGON ARMADO', // 5
        'Rampas de Escaleras', // 6
        'M3', // 7
        'TOTAL GASTOS DIRECTOS', // 8
        'GASTOS INDIRECTOS', // 9
        'Dirección técnica', // 10
      ];

      // Simula exactamente el bug real del usuario en fila 24.01:
      // Fórmula de cantidad: =C99+C100+C101 con valor cacheado 322.752
      // Fórmula de precio: ='APU'!E11870 con valor cacheado 242.03
      const sheetXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1">
      <c r="A1"><f>+A0+24</f><v>24</v></c>
      <c r="B1" t="s"><v>0</v></c>
    </row>
    <row r="2">
      <c r="A2"><f>+A1+0.01</f><v>24.01</v></c>
      <c r="B2" t="s"><v>1</v></c>
      <c r="C2"><f>C99+C100+C101</f><v>322.752</v></c>
      <c r="D2" t="s"><v>2</v></c>
      <c r="E2"><f>'APU'!E11870</f><v>242.03</v></c>
      <c r="F2"><f>C2*E2</f><v>78115.66656</v></c>
    </row>
    <row r="3">
      <c r="A3"><v>25</v></c>
      <c r="B3" t="s"><v>3</v></c>
    </row>
    <row r="4">
      <c r="A4"><v>25.01</v></c>
      <c r="B4" t="s"><v>4</v></c>
      <c r="C4"><v>205</v></c>
      <c r="D4" t="s"><v>2</v></c>
      <c r="E4"><v>1249.12</v></c>
    </row>
    <row r="5">
      <c r="A5"><v>2</v></c>
      <c r="B5" t="s"><v>5</v></c>
    </row>
    <row r="6">
      <c r="A6"><v>2.05</v></c>
      <c r="B6" t="s"><v>6</v></c>
      <c r="C6"><v>0</v></c>
      <c r="D6" t="s"><v>7</v></c>
      <c r="E6"><v>46855.61</v></c>
    </row>
    <row r="7">
      <c r="B7" t="s"><v>8</v></c>
      <c r="F7"><f>SUM(F1:F6)</f><v>18523502.86</v></c>
    </row>
    <row r="8">
      <c r="B8" t="s"><v>9</v></c>
    </row>
    <row r="9">
      <c r="A9"><v>1</v></c>
      <c r="B9" t="s"><v>10</v></c>
      <c r="E9"><v>10</v></c>
    </row>
  </sheetData>
</worksheet>''';

      final bytes = _buildMockXlsx(
        sharedStrings: sharedStrings,
        sheetXml: sheetXml,
      );

      final partidas = ExcelParser.parseExcelBytes(bytes);

      // Debe detectar 3 partidas y detenerse antes de TOTAL GASTOS DIRECTOS / GASTOS INDIRECTOS
      expect(partidas.length, 3);

      // Partida 1: PINTURA
      expect(partidas[0]['descripcion'], 'PINTURA');
      final pinturaSubs = partidas[0]['subpartidas'] as List;
      expect(pinturaSubs.length, 1);
      expect(pinturaSubs[0]['cantidad'], closeTo(322.752, 0.0001));
      expect(pinturaSubs[0]['costo_unitario'], closeTo(242.03, 0.0001));
      final pinturaTotal =
          (pinturaSubs[0]['cantidad'] as double) *
          (pinturaSubs[0]['costo_unitario'] as double);
      expect(pinturaTotal, closeTo(78115.67, 0.01));

      // Partida 2: MISCELANEOS
      expect(partidas[1]['descripcion'], 'MISCELANEOS');
      final miscSubs = partidas[1]['subpartidas'] as List;
      expect(miscSubs.length, 1);
      expect(miscSubs[0]['cantidad'], 205.0);
      expect(miscSubs[0]['costo_unitario'], 1249.12);

      // Partida 3: HORMIGON ARMADO con sub-partida en cantidad 0
      expect(partidas[2]['descripcion'], 'HORMIGON ARMADO');
      final haSubs = partidas[2]['subpartidas'] as List;
      expect(haSubs.length, 1);
      expect(haSubs[0]['descripcion'], 'Rampas de Escaleras');
      expect(haSubs[0]['cantidad'], 0.0);
      expect(haSubs[0]['costo_unitario'], 46855.61);
    },
  );
}
