import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/calibration_log_entry.dart';
import 'calibration_certificate_data.dart';

/// Builds the one-page A4 certificate represented by the approved template.
Future<Uint8List> generateCalibrationCertificatePdf({
  required CalibrationLogEntry record,
  required String nodeRole,
  required String signerName,
  required Uint8List signaturePng,
  DateTime? signedAt,
}) async {
  final values = VerifiedVoltageCalibration.tryFrom(record);
  if (values == null) {
    throw ArgumentError(
      'Certificate requires a verified committed CAL_VOLT record.',
    );
  }
  final signed = signedAt ?? DateTime.now().toUtc();
  final certificateNumber =
      'UBM-CAL-${_compactDate(record.timestamp)}-${record.id.toString().padLeft(3, '0')}';
  final document = pw.Document();
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(51, 55, 51, 42),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('ULINK BATTERY MONITOR', style: _text(11, bold: true)),
              pw.Text(
                'Certificate No. $certificateNumber',
                style: _text(8, bold: true),
              ),
            ],
          ),
          pw.SizedBox(height: 13),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text('CALIBRATION CERTIFICATE', style: _text(21, bold: true)),
              pw.Text(
                'Template revision 1.0',
                style: _text(8, color: PdfColors.grey700),
              ),
            ],
          ),
          pw.SizedBox(height: 5),
          pw.Container(
            color: PdfColors.grey200,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: pw.Text(
              'IMPLEMENTATION TEMPLATE - NOT AN ACCREDITED OR ISSUED CERTIFICATE',
              style: _text(8, bold: true),
            ),
          ),
          pw.SizedBox(height: 20),
          _section('1  IDENTIFICATION AND SCOPE'),
          pw.SizedBox(height: 18),
          _fourCellTable([
            _cell(
              'ITEM CALIBRATED',
              'Universal Battery Monitor voltage channel',
              shaded: true,
            ),
            _cell(
              'DEVICE SERIAL / NODE',
              '${record.deviceId} / $nodeRole',
              shaded: true,
            ),
            _cell('CALIBRATION DATE AND TIME', _humanDate(record.timestamp)),
            _cell(
              'CUSTOMER / LOCATION',
              'To be populated by the approved workflow',
            ),
          ]),
          pw.SizedBox(height: 20),
          _section('2  METHOD, TRACEABILITY AND CONDITIONS'),
          pw.SizedBox(height: 18),
          _fourCellTable([
            _cell(
              'METHOD / PROCEDURE',
              'UBM-MET-CAL-001 - controlled procedure and revision required',
              shaded: true,
            ),
            _cell(
              'REFERENCE STANDARD',
              'ID, certificate number and due date required',
              shaded: true,
            ),
            _cell(
              'ENVIRONMENTAL CONDITIONS',
              'Temperature, humidity and stabilization time required',
            ),
            _cell(
              'TRACEABILITY STATEMENT',
              'SI traceability via documented reference standard required',
            ),
          ]),
          pw.SizedBox(height: 20),
          _section('3  RESULTS'),
          _resultsTable(values),
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
              '* A PASS/FAIL statement may be issued only when the approved tolerance and decision rule are available.',
              style: _text(6.8, italic: true, color: PdfColors.grey700),
            ),
          ),
          pw.SizedBox(height: 7),
          _section('4  UNCERTAINTY, DECISION RULE AND STATEMENT'),
          pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600),
            ),
            padding: const pw.EdgeInsets.all(8),
            child: pw.Text(
              'Measurement uncertainty shall be evaluated and reported in accordance with the laboratory method and the GUM (JCGM 100) approach. Report expanded uncertainty U, coverage factor k, coverage probability and applicable contributors. A conformity statement requires an agreed tolerance and decision rule. This is a development-template record, not a statement of accredited conformity.',
              style: _text(7.1),
            ),
          ),
          pw.SizedBox(height: 12),
          _section('5  AUTHORIZATION'),
          _authorization(signerName, signaturePng, signed),
          pw.Spacer(),
          pw.Container(height: .7, color: PdfColors.black),
          pw.SizedBox(height: 7),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Report structure designed for ISO/IEC 17025:2017 reporting principles; GUM (JCGM 100) uncertainty; ISO 10012 measurement management.',
                style: _text(6.5, color: PdfColors.grey700),
              ),
              pw.Text(
                'Page 1 of 1',
                style: _text(6.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return document.save();
}

pw.TextStyle _text(
  double size, {
  bool bold = false,
  bool italic = false,
  PdfColor? color,
}) => pw.TextStyle(
  fontSize: size,
  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
  color: color,
);

pw.Widget _section(String label) => pw.Container(
  color: PdfColors.black,
  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
  child: pw.Text(label, style: _text(8.5, bold: true, color: PdfColors.white)),
);

_Cell _cell(String label, String value, {bool shaded = false}) =>
    _Cell(label, value, shaded);

pw.Widget _fourCellTable(List<_Cell> cells) => pw.Table(
  border: pw.TableBorder.all(color: PdfColors.grey600, width: .5),
  children: [
    pw.TableRow(children: [_cellWidget(cells[0]), _cellWidget(cells[1])]),
    pw.TableRow(children: [_cellWidget(cells[2]), _cellWidget(cells[3])]),
  ],
);

pw.Widget _cellWidget(_Cell cell) => pw.Container(
  height: 48,
  color: cell.shaded ? PdfColors.grey200 : null,
  padding: const pw.EdgeInsets.fromLTRB(10, 7, 8, 5),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        cell.label,
        style: _text(6.5, bold: true, color: PdfColors.grey700),
      ),
      pw.SizedBox(height: 5),
      pw.Text(cell.value, style: _text(cell.value.length > 40 ? 7.2 : 9)),
    ],
  ),
);

pw.Widget _resultsTable(VerifiedVoltageCalibration values) => pw.Table(
  border: pw.TableBorder.all(color: PdfColors.grey600, width: .5),
  columnWidths: const {
    0: pw.FlexColumnWidth(1.35),
    1: pw.FlexColumnWidth(1.02),
    2: pw.FlexColumnWidth(1.02),
    3: pw.FlexColumnWidth(1.02),
    4: pw.FlexColumnWidth(1),
    5: pw.FlexColumnWidth(1),
    6: pw.FlexColumnWidth(1.15),
  },
  children: [
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children:
          [
                'Measurand',
                'Reference',
                'As received',
                'As left',
                'Error',
                'Expanded U',
                'Conformity',
              ]
              .map(
                (label) => pw.Padding(
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Text(
                    label,
                    textAlign: pw.TextAlign.center,
                    style: _text(7, bold: true),
                  ),
                ),
              )
              .toList(),
    ),
    pw.TableRow(
      children:
          [
                'DC voltage',
                '${values.referenceVoltage.toStringAsFixed(3)} V',
                '${values.detectedVoltage.toStringAsFixed(3)} V',
                '${values.calibratedVoltage.toStringAsFixed(3)} V',
                '${(values.calibratedVoltage - values.referenceVoltage).toStringAsFixed(3)} V',
                'To be\ncalculated',
                'Not stated*',
              ]
              .map(
                (value) => pw.Container(
                  height: 38,
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Text(value, style: _text(7.2)),
                ),
              )
              .toList(),
    ),
  ],
);

pw.Widget _authorization(
  String signerName,
  Uint8List signaturePng,
  DateTime signed,
) => pw.Table(
  border: pw.TableBorder.all(color: PdfColors.grey600, width: .5),
  children: [
    pw.TableRow(
      children: [
        _authorizationCell(
          'Performed by / technician',
          signerName,
          signaturePng,
          signed,
        ),
        _authorizationCell(
          'Reviewed and authorized by',
          'Name: authorized signatory required',
          null,
          signed,
        ),
      ],
    ),
  ],
);

pw.Widget _authorizationCell(
  String heading,
  String name,
  Uint8List? signature,
  DateTime signed,
) => pw.Container(
  height: 74,
  padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 5),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(heading, style: _text(8, bold: true)),
      pw.SizedBox(height: 3),
      pw.Text(
        name.startsWith('Name:') ? name : 'Name: $name',
        style: _text(7, color: PdfColors.grey700),
      ),
      pw.Expanded(
        child: signature == null
            ? pw.SizedBox()
            : pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Image(
                  pw.MemoryImage(signature),
                  fit: pw.BoxFit.contain,
                ),
              ),
      ),
      pw.Container(height: .5, color: PdfColors.black),
      pw.SizedBox(height: 3),
      pw.Text(
        'Digital signature / ${_humanDate(signed)}',
        style: _text(6.2, color: PdfColors.grey700),
      ),
    ],
  ),
);

String _compactDate(DateTime value) =>
    '${value.year}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}';

String _humanDate(DateTime value) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final utc = value.toUtc();
  final hour = utc.hour % 12 == 0 ? 12 : utc.hour % 12;
  final period = utc.hour >= 12 ? 'PM' : 'AM';
  return '${utc.day.toString().padLeft(2, '0')} ${months[utc.month - 1]} ${utc.year}, ${hour.toString().padLeft(2, '0')}:${utc.minute.toString().padLeft(2, '0')} $period UTC';
}

class _Cell {
  const _Cell(this.label, this.value, this.shaded);
  final String label;
  final String value;
  final bool shaded;
}
