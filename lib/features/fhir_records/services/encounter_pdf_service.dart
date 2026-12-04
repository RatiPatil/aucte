import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../encounters/models/encounter_model.dart';
import '../models/fhir_models.dart';

abstract final class EncounterPdfService {
  static const _teal = PdfColor.fromInt(0xff09625c);
  static const _ink = PdfColor.fromInt(0xff17332f);
  static const _muted = PdfColor.fromInt(0xff4e6864);

  static Future<Uint8List> build(
    FhirBundleModel bundle, {
    EncounterModel? encounter,
  }) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
    );
    final document = pw.Document(
      title: 'AUCTE Clinical Encounter Summary',
      author: 'AUCTE',
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    final patient = bundle.patient;
    final practitioner = bundle.practitioner;
    final visitDate = bundle.encounter.period.start ?? bundle.timestamp;
    final complaint =
        encounter?.chiefComplaint ?? bundle.encounter.reasonCodes.join('; ');
    final notes = encounter?.clinicalNotes ?? '';
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          margin: const pw.EdgeInsets.only(bottom: 14),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _teal, width: 1.5)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'AUCTE',
                style: pw.TextStyle(
                  color: _teal,
                  fontSize: 17,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'CLINICAL DOCUMENTATION',
                style: const pw.TextStyle(color: _muted, fontSize: 9),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Confidential clinical record',
                style: const pw.TextStyle(color: _muted, fontSize: 9),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(color: _muted, fontSize: 9),
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.Text(
            'Clinical Encounter Summary',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          _section('Patient and encounter'),
          _details([
            ['Patient name', patient.name, 'Patient ID', patient.id],
            [
              'Date of birth',
              _date(patient.birthDate),
              'Gender',
              patient.gender,
            ],
            [
              'Encounter ID',
              bundle.encounter.id,
              'Date',
              _date(visitDate.toLocal()),
            ],
            [
              'Practitioner',
              practitioner.name,
              'Status',
              bundle.encounter.status,
            ],
            if (practitioner.institution.trim().isNotEmpty)
              ['Institution', practitioner.institution, '', ''],
          ]),
          _section('Clinical findings'),
          _table(
            headers: ['Finding', 'Details'],
            rows: [
              ..._noteRows('Chief complaint', complaint),
              ..._noteRows('Clinical notes', notes),
            ],
            widths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(3)},
          ),
          _section('Diagnoses and codes'),
          _table(
            headers: [
              'Diagnosis',
              'NAMASTE',
              'ICD-11 TM2',
              'ICD-11 biomedicine',
            ],
            rows: [
              if (bundle.conditions.isEmpty)
                ['No diagnoses recorded', '', '', ''],
              for (final condition in bundle.conditions)
                [
                  condition.term.namasteTerm,
                  _value(condition.term.namasteCode),
                  _value(condition.term.tm2Code),
                  _value(condition.term.biomedicineCode),
                ],
            ],
            widths: const {
              0: pw.FlexColumnWidth(1.65),
              1: pw.FlexColumnWidth(1),
              2: pw.FlexColumnWidth(1),
              3: pw.FlexColumnWidth(1.1),
            },
          ),
          if (bundle.conditions.any((condition) => condition.term.isDemo))
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 5),
              child: pw.Text(
                'Includes demonstration terminology codes.',
                style: const pw.TextStyle(color: _muted, fontSize: 9),
              ),
            ),
          _section('Record information'),
          _details([
            [
              'FHIR bundle ID',
              bundle.id,
              'Recorded consent',
              bundle.consent?.status ?? 'Not recorded',
            ],
          ]),
        ],
      ),
    );
    return document.save();
  }

  static String _date(DateTime value) =>
      value.toIso8601String().substring(0, 10);

  static pw.Widget _section(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 5),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        color: _teal,
        fontSize: 13,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );

  static String fileName(FhirBundleModel bundle) {
    final name = _filenamePart(bundle.patient.name, 'Patient', 28);
    final patientId = _filenamePart(bundle.patient.id, 'Unknown-ID', 16);
    final encounterId = _filenamePart(bundle.encounter.id, 'Encounter', 16);
    return 'AUCTE-$name-$patientId-$encounterId.pdf';
  }

  static String _filenamePart(String value, String fallback, int maxLength) {
    final safe = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '-')
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[. -]+$|^[. -]+'), '');
    if (safe.isEmpty) return fallback;
    return String.fromCharCodes(safe.runes.take(maxLength));
  }

  static String _value(String value) =>
      value.trim().isEmpty ? 'Not recorded' : value;

  static pw.Widget _details(List<List<String>> rows) => _table(
    headers: ['Field', 'Value', 'Field', 'Value'],
    rows: rows.map((row) {
      return [
        row[0],
        _value(row[1]),
        row[2],
        if (row[2].isEmpty) '' else _value(row[3]),
      ];
    }).toList(),
    widths: const {
      0: pw.FlexColumnWidth(1),
      1: pw.FlexColumnWidth(1.6),
      2: pw.FlexColumnWidth(1),
      3: pw.FlexColumnWidth(1.6),
    },
  );

  static pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    required Map<int, pw.TableColumnWidth> widths,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: rows,
    headerAlignment: pw.Alignment.centerLeft,
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    headerDecoration: const pw.BoxDecoration(color: _teal),
    oddRowDecoration: const pw.BoxDecoration(
      color: PdfColor.fromInt(0xfff1f8f6),
    ),
    headerStyle: pw.TextStyle(
      color: PdfColors.white,
      fontSize: 9,
      fontWeight: pw.FontWeight.bold,
    ),
    cellStyle: const pw.TextStyle(color: _ink, fontSize: 9),
    columnWidths: widths,
    border: pw.TableBorder.all(
      color: const PdfColor.fromInt(0xffcbded9),
      width: 0.5,
    ),
  );

  static Iterable<List<String>> _noteRows(String label, String value) sync* {
    final text = value.trim();
    if (text.isEmpty) {
      yield [label, 'Not recorded'];
      return;
    }
    final words = text.split(RegExp(r'\s+'));
    for (var offset = 0; offset < words.length; offset += 65) {
      yield [
        if (offset == 0) label else '$label (continued)',
        words.skip(offset).take(65).join(' '),
      ];
    }
  }
}
