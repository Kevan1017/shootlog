import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';

const _wordNamespace =
    'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

/// 把一批日报按日期升序拼成 docx 字节（WordprocessingML，无需第三方 Word 库）。
///
/// 文档只有「日期 + 内容」，日期不带星期、不打印标题，每天之间空一行。
Uint8List buildDailyLogDocx({required List<DailyReport> reports}) {
  final ordered = [...reports]..sort((a, b) => a.date.compareTo(b.date));
  final body = StringBuffer();
  for (var index = 0; index < ordered.length; index++) {
    final report = ordered[index];
    body.write(_paragraph(formatDate(report.date), spaceAfter: 60));
    final content = (report.content ?? '').trim();
    if (content.isNotEmpty) {
      for (final line in content.split('\n')) {
        body.write(_paragraph(line, spaceAfter: 40));
      }
    }
    if (index != ordered.length - 1) {
      body.write(_paragraph('', spaceAfter: 0));
    }
  }

  return _encodeDocument(body.toString());
}

/// 把可编辑的周期摘要导出为 docx：首行作为标题加粗，其余按行分段。
Uint8List buildSummaryDocx({required String content}) {
  final lines = content.replaceAll('\r\n', '\n').split('\n');
  final body = StringBuffer();
  var titleWritten = false;
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      body.write(_paragraph('', spaceAfter: 0));
      continue;
    }
    final isTitle = !titleWritten;
    if (isTitle) titleWritten = true;
    body.write(
      _paragraph(
        line,
        bold: isTitle,
        size: isTitle ? 30 : 22,
        spaceAfter: 60,
      ),
    );
  }
  return _encodeDocument(body.toString());
}

Uint8List _encodeDocument(String body) {
  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="$_wordNamespace"><w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" '
      'w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';

  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes('[Content_Types].xml', utf8.encode(_contentTypes)),
    )
    ..addFile(ArchiveFile.bytes('_rels/.rels', utf8.encode(_packageRels)))
    ..addFile(ArchiveFile.bytes('word/document.xml', utf8.encode(document)))
    ..addFile(ArchiveFile.bytes('word/styles.xml', utf8.encode(_styles)))
    ..addFile(
      ArchiveFile.bytes('word/_rels/document.xml.rels', utf8.encode(_docRels)),
    );

  return ZipEncoder().encodeBytes(archive);
}

String _paragraph(
  String text, {
  bool bold = false,
  int size = 22,
  String? color,
  int spaceAfter = 0,
}) {
  final props = StringBuffer('<w:rPr>');
  if (bold) props.write('<w:b/>');
  if (color != null) props.write('<w:color w:val="$color"/>');
  props.write('<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr>');
  final runs = text.isEmpty
      ? ''
      : '<w:r>$props<w:t xml:space="preserve">${_escape(text)}</w:t></w:r>';
  return '<w:p><w:pPr><w:spacing w:after="$spaceAfter"/></w:pPr>$runs</w:p>';
}

String _escape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

const _contentTypes =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" '
    'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '<Override PartName="/word/styles.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
    '</Types>';

const _packageRels =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
    'Target="word/document.xml"/></Relationships>';

const _docRels =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
    'Target="styles.xml"/></Relationships>';

const _styles =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:styles xmlns:w="$_wordNamespace"><w:docDefaults>'
    '<w:rPrDefault><w:rPr>'
    '<w:rFonts w:ascii="Microsoft YaHei" w:eastAsia="Microsoft YaHei" '
    'w:hAnsi="Microsoft YaHei" w:cs="Microsoft YaHei"/>'
    '<w:sz w:val="22"/><w:szCs w:val="22"/>'
    '</w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="0" w:line="300" '
    'w:lineRule="auto"/></w:pPr></w:pPrDefault>'
    '</w:docDefaults></w:styles>';
