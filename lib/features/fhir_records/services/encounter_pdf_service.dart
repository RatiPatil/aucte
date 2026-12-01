import 'dart:typed_data';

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
  }) {
    final document = pw.Document(
      title: 'AUCTE Clinical Encounter Summary',
      author: 'AUCTE',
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
          _field('Encounter ID', bundle.encounter.id),
          _field('Encounter date', _date(visitDate.toLocal())),
          _field('Status', bundle.encounter.status),
          _section('Patient'),
          _field('Full name', patient.name),
          _field('Patient ID', patient.id),
          _field('Date of birth', _date(patient.birthDate)),
          _field('Gender', patient.gender),
          _section('Practitioner'),
          _field('Name', practitioner.name),
          if (practitioner.institution.trim().isNotEmpty)
            _field('Institution', practitioner.institution),
          _section('Clinical findings'),
          ..._paragraphs('Chief complaint', complaint),
          ..._paragraphs('Clinical notes', notes),
          _section('Diagnoses and codes'),
          if (bundle.conditions.any((condition) => condition.term.isDemo))
            pw.Text(
              'Includes demonstration terminology codes.',
              style: const pw.TextStyle(color: _muted, fontSize: 9),
            ),
          if (bundle.conditions.isEmpty) pw.Text('No diagnoses recorded.'),
          for (final condition in bundle.conditions) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              condition.term.namasteTerm,
              style: pw.TextStyle(
                color: _ink,
                fontWeight: pw.FontWeight.bold,
                fontSize: 11,
              ),
            ),
            _field('NAMASTE', condition.term.namasteCode),
            _field('ICD-11 TM2', condition.term.tm2Code),
            _field('ICD-11 biomedicine', condition.term.biomedicineCode),
          ],
          _section('Record information'),
          _field('FHIR bundle ID', bundle.id),
          _field('Recorded consent', bundle.consent?.status ?? 'Not recorded'),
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

  static pw.Widget _field(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.RichText(
      text: pw.TextSpan(
        style: const pw.TextStyle(color: _ink, fontSize: 10),
        children: [
          pw.TextSpan(
            text: '$label: ',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.TextSpan(text: value.trim().isEmpty ? 'Not recorded' : value),
        ],
      ),
    ),
  );

  static Iterable<pw.Widget> _paragraphs(String label, String value) sync* {
    if (value.trim().isEmpty) {
      yield _field(label, 'Not recorded');
      return;
    }
    yield pw.Text(
      label,
      style: pw.TextStyle(
        color: _ink,
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
      ),
    );
    // Keep long notes paginatable even if entered as a single paragraph.
    final words = value.trim().split(RegExp(r'\s+'));
    for (var offset = 0; offset < words.length; offset += 75) {
      yield pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Text(
          words.skip(offset).take(75).join(' '),
          style: const pw.TextStyle(color: _ink, fontSize: 10),
        ),
      );
    }
  }
}
