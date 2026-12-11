import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../../../core/theme/ai_agent_theme.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/page_range_parser.dart';
import '../../pdf_intelligence/models/ai_summary_model.dart';
import '../../pdf_intelligence/models/pdf_translation_model.dart';
import '../../pdf_tools/screens/edit_pdf_screen.dart';
import '../../pdf_tools/screens/scan_to_pdf_screen.dart';
import '../../pdf_tools/services/advanced_split_mix_engine.dart';
import '../../pdf_tools/services/local_pdf_service.dart';
import '../../pdf_tools/services/metadata_structure_engine.dart';
import '../../pdf_tools/services/page_layout_engine.dart';

class ToolConfigPromptCard extends StatefulWidget {
  final String toolId;
  final String toolName;
  final String filePath;
  final String fileName;
  final List<String> filePaths;
  final int originalSizeBytes;
  final Map<String, dynamic> prefillParams;
  final bool isProcessing;
  final void Function(Map<String, dynamic> params, List<String> orderedPaths) onConfirm;
  final VoidCallback onCancel;

  const ToolConfigPromptCard({
    super.key,
    required this.toolId,
    required this.toolName,
    required this.filePath,
    required this.fileName,
    this.filePaths = const [],
    this.originalSizeBytes = 0,
    this.prefillParams = const {},
    this.isProcessing = false,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  State<ToolConfigPromptCard> createState() => _ToolConfigPromptCardState();
}

class _ToolConfigPromptCardState extends State<ToolConfigPromptCard> {
  bool _loadingInfo = true;
  int _pageCount = 0;

  // Split by Size
  final TextEditingController _sizeController = TextEditingController();
  String _sizeUnit = 'KB';

  // Split by Text
  final TextEditingController _textController = TextEditingController();
  bool _matchCase = false;
  List<TextMatchPage> _textMatches = [];
  bool _textSearched = false;

  // Split by Bookmarks
  List<BookmarkNode> _bookmarks = [];
  final Set<String> _selectedBookmarkTitles = {};
  int _bookmarkLevel = 1;

  // Grayscale
  int _grayscaleDpi = 150;

  // Resize
  String _resizeStandard = 'a4';
  String _resizeOrientation = 'auto';
  final TextEditingController _customWidthCtrl = TextEditingController(text: '595');
  final TextEditingController _customHeightCtrl = TextEditingController(text: '842');

  // Remove Annotations
  Map<String, int> _annotationCounts = {};
  final Set<String> _selectedAnnotationTypes = {};

  // Deskew
  double _deskewAngle = 0.0;
  bool _autoDetectSkew = true;

  // Summarizer
  SummaryMode _summaryMode = SummaryMode.detailed;
  String _summaryLength = 'Medium (≈ 5–8 points)';
  String _summaryLanguage = 'Auto Detect';
  String _summaryExportFormat = 'txt';
  final TextEditingController _customSummaryCtrl = TextEditingController();

  // Remove Pages / Extract Pages
  Uint8List? _pdfBytes;
  final Set<int> _selectedPages = <int>{};
  int _currentPreviewPage = 1;
  final Map<int, Future<Uint8List?>> _thumbFutures = {};
  final Map<int, Future<Uint8List?>> _previewFutures = {};

  // Repair PDF
  bool _fixFileStructure = true;
  bool _recoverPages = false;
  bool _fixContent = false;
  bool _fixFormatting = false;

  // OCR PDF
  bool _ocrExtractImages = false;
  String _ocrLanguage = 'Auto Detect';
  String _ocrPageRangeMode = 'All Pages';
  final TextEditingController _ocrRangeCtrl = TextEditingController(text: '1-3');
  String _ocrExportFormat = 'txt';

  // Compare PDF
  final Map<String, int> _fileSizes = {};

  // Redact PDF
  final Set<String> _redactCategories = {'personal', 'email', 'id_numbers'};
  final TextEditingController _redactCustomCtrl = TextEditingController();
  List<Map<String, String>> _detectedSensitiveItems = [];
  final Set<String> _selectedRedactValues = {};
  bool _redactScanned = false;

  // Alternate & Mix
  late List<String> _orderedPaths;
  final Map<String, int> _filePageCounts = {};
  String _mixMode = 'interleave';
  String _unmatchedBehavior = 'append';
  final TextEditingController _customMixOrderCtrl = TextEditingController(text: 'A1, B1, A2, B2');

  // Automated Workflows
  final TextEditingController _workflowNameCtrl = TextEditingController(text: 'Scan & Process');
  String _workflowTemplate = 'scan_process';
  final List<Map<String, dynamic>> _workflowSteps = [];
  String _nextStepToolId = 'pdf_grayscale';

  // Organize PDF
  final List<Map<String, dynamic>> _organizePages = [];

  // Scan to PDF
  final List<String> _scanImagePaths = [];
  bool _scanFitToA4 = true;
  String? _scanStatusMessage;

  // Add Page Numbers
  final TextEditingController _pnStartCtrl = TextEditingController(text: '1');
  final TextEditingController _pnRangeCtrl = TextEditingController();
  String _pnRangeMode = 'All Pages';
  String _pnFormat = 'Page {n} of {total}';
  String _pnPosition = 'bottomCenter';
  double _pnFontSize = 12.0;
  int _pnColorValue = 0xFF000000;

  // Add Watermark
  final TextEditingController _wmTextCtrl = TextEditingController(text: 'CONFIDENTIAL');
  final TextEditingController _wmRangeCtrl = TextEditingController();
  String _wmRangeMode = 'All Pages';
  bool _wmIsImage = false;
  String? _wmImagePath;
  double _wmFontSize = 42.0;
  double _wmOpacity = 0.30;
  double _wmRotation = -45.0;
  String _wmPosition = 'diagonal';
  int _wmColorValue = 0xFF9E9E9E;

  // Crop PDF
  double _cropLeft = 20.0;
  double _cropTop = 20.0;
  double _cropRight = 20.0;
  double _cropBottom = 20.0;
  String _cropScope = 'All Pages';
  final TextEditingController _cropRangeCtrl = TextEditingController(text: '1');

  static const Map<String, String> _workflowSupportedTools = {
    'pdf_grayscale': 'Grayscale PDF',
    'pdf_resize': 'Resize PDF (A4)',
    'pdf_deskew': 'Deskew PDF',
    'pdf_remove_annotations': 'Remove Annotations',
    'pdf_rotate': 'Rotate 90°',
    'pdf_watermark': 'Add Watermark',
    'pdf_summarize': 'AI PDF Summarizer',
  };

  @override
  void initState() {
    super.initState();
    _orderedPaths = widget.filePaths.isNotEmpty
        ? List<String>.from(widget.filePaths)
        : [widget.filePath];
    _applyPrefills();
    _inspectDocument();
  }

  void _applyPrefills() {
    final p = widget.prefillParams;
    if (widget.toolId == 'pdf_split_by_size' && p['prefillTargetSizeBytes'] is num) {
      final bytes = (p['prefillTargetSizeBytes'] as num).toInt();
      if (bytes >= 1024 * 1024) {
        _sizeUnit = 'MB';
        _sizeController.text = (bytes / (1024 * 1024)).toStringAsFixed(1);
      } else {
        _sizeUnit = 'KB';
        _sizeController.text = (bytes / 1024).round().toString();
      }
    }
    if (widget.toolId == 'pdf_resize') {
      if (p['prefillStandard'] is String) _resizeStandard = p['prefillStandard'].toString();
      if (p['prefillOrientation'] is String) _resizeOrientation = p['prefillOrientation'].toString();
    }
    if (widget.toolId == 'pdf_summarize') {
      if (p['prefillMode'] is String) {
        final k = p['prefillMode'].toString().toLowerCase();
        _summaryMode = SummaryMode.values.firstWhere(
          (m) => m.name.toLowerCase() == k,
          orElse: () => SummaryMode.executive,
        );
      }
      if (p['prefillLanguage'] is String) {
        _summaryLanguage = findLanguageByCode(p['prefillLanguage'].toString()).name;
      }
    }
    if (widget.toolId == 'automated_workflows') {
      _applyWorkflowTemplate('scan_process');
    }
    if (widget.toolId == 'pdf_watermark' && p['text'] is String && (p['text'] as String).trim().isNotEmpty) {
      _wmTextCtrl.text = p['text'].toString().trim();
    }
    if (widget.toolId == 'pdf_page_numbers') {
      if (p['startNumber'] is num) _pnStartCtrl.text = (p['startNumber'] as num).toInt().toString();
      if (p['position'] is String) _pnPosition = p['position'].toString();
      if (p['pageRange'] is String && (p['pageRange'] as String).trim().isNotEmpty) {
        _pnRangeMode = 'Custom Range';
        _pnRangeCtrl.text = p['pageRange'].toString();
      }
    }
  }

  void _applyWorkflowTemplate(String templateId) {
    _workflowTemplate = templateId;
    _workflowSteps.clear();
    if (templateId == 'scan_process') {
      _workflowNameCtrl.text = 'Scan & Process';
      _workflowSteps.addAll([
        {'toolId': 'pdf_deskew', 'toolName': 'Deskew PDF', 'params': {'autoDetect': true}},
        {'toolId': 'pdf_grayscale', 'toolName': 'Grayscale PDF', 'params': {'dpi': 150}},
      ]);
    } else if (templateId == 'prepare_document') {
      _workflowNameCtrl.text = 'Prepare Document';
      _workflowSteps.addAll([
        {'toolId': 'pdf_resize', 'toolName': 'Resize PDF (A4)', 'params': {'standard': 'a4', 'orientation': 'auto'}},
        {'toolId': 'pdf_remove_annotations', 'toolName': 'Remove Annotations', 'params': <String, dynamic>{}},
      ]);
    } else if (templateId == 'convert_share') {
      _workflowNameCtrl.text = 'Convert & Share';
      _workflowSteps.addAll([
        {'toolId': 'pdf_to_markdown', 'toolName': 'PDF to Markdown', 'params': <String, dynamic>{}},
      ]);
    } else {
      _workflowNameCtrl.text = 'Custom Workflow';
      _workflowSteps.add({
        'toolId': 'pdf_grayscale',
        'toolName': 'Grayscale PDF',
        'params': <String, dynamic>{},
      });
    }
  }

  @override
  void dispose() {
    _sizeController.dispose();
    _textController.dispose();
    _customWidthCtrl.dispose();
    _customHeightCtrl.dispose();
    _customSummaryCtrl.dispose();
    _redactCustomCtrl.dispose();
    _customMixOrderCtrl.dispose();
    _workflowNameCtrl.dispose();
    _ocrRangeCtrl.dispose();
    _pnStartCtrl.dispose();
    _pnRangeCtrl.dispose();
    _wmTextCtrl.dispose();
    _wmRangeCtrl.dispose();
    _cropRangeCtrl.dispose();
    super.dispose();
  }

  Future<void> _inspectDocument() async {
    try {
      final file = File(widget.filePath);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        if (widget.toolId == 'pdf_remove_pages' ||
            widget.toolId == 'pdf_extract_pages' ||
            widget.toolId == 'pdf_organize' ||
            widget.toolId == 'pdf_page_numbers' ||
            widget.toolId == 'pdf_watermark' ||
            widget.toolId == 'pdf_crop' ||
            widget.toolId == 'pdf_edit') {
          _pdfBytes = bytes;
        }
        try {
          final doc = sf.PdfDocument(inputBytes: bytes);
          _pageCount = doc.pages.count;
          doc.dispose();
        } catch (_) {
          // Damaged PDFs (e.g. Repair PDF) may fail strict parsing; allow tool config to open.
          _pageCount = 0;
        }
        if (widget.toolId == 'pdf_organize' && _pageCount > 0) {
          _organizePages
            ..clear()
            ..addAll(
              List.generate(
                _pageCount,
                (i) => <String, dynamic>{
                  'id': 'p_$i',
                  'originalPageIndex': i,
                  'rotation': 0,
                  'isDeleted': false,
                },
              ),
            );
        }
      }
      if (widget.toolId == 'pdf_split_by_bookmarks') {
        _bookmarks = await SplitByBookmarkEngine.extractBookmarks(File(widget.filePath));
        for (final b in _bookmarks) {
          if (b.level == 1) _selectedBookmarkTitles.add(b.title);
        }
      } else if (widget.toolId == 'pdf_remove_annotations') {
        _annotationCounts = await RemoveAnnotationsEngine.inspectAnnotationTypes(File(widget.filePath));
        _selectedAnnotationTypes.addAll(_annotationCounts.keys);
      } else if (widget.toolId == 'pdf_deskew') {
        _deskewAngle = await DeskewPdfEngine.detectSkewAngle(File(widget.filePath));
      } else if (widget.toolId == 'pdf_alternate_mix' ||
          widget.toolId == 'pdf_compare' ||
          widget.toolId == 'pdf_merge') {
        for (final p in _orderedPaths) {
          final f = File(p);
          if (f.existsSync()) {
            _fileSizes[p] = f.lengthSync();
            final d = sf.PdfDocument(inputBytes: await f.readAsBytes());
            _filePageCounts[p] = d.pages.count;
            d.dispose();
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingInfo = false);
  }

  Future<void> _detectTextMatches() async {
    final q = _textController.text.trim();
    if (q.isEmpty) return;
    final matches = await SplitByTextEngine.findTextMatches(
      file: File(widget.filePath),
      pattern: q,
      caseSensitive: _matchCase,
    );
    if (!mounted) return;
    setState(() {
      _textMatches = matches;
      _textSearched = true;
    });
  }

  Future<void> _scanSensitiveInfo() async {
    final items = await LocalPdfService.detectSensitiveItems(
      file: File(widget.filePath),
      categories: _redactCategories,
      customKeywords: _redactCustomCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _detectedSensitiveItems = items;
      _selectedRedactValues
        ..clear()
        ..addAll(items.map((e) => e['value']!));
      _redactScanned = true;
    });
  }

  bool get _canConfirm {
    if (widget.isProcessing || _loadingInfo) return false;
    switch (widget.toolId) {
      case 'pdf_split_by_size':
        final v = double.tryParse(_sizeController.text.trim());
        return v != null && v > 0;
      case 'pdf_split_by_text':
        return _textController.text.trim().isNotEmpty && _textMatches.isNotEmpty;
      case 'pdf_split_in_half':
        return _pageCount >= 2;
      case 'pdf_split_by_bookmarks':
        return _bookmarks.isNotEmpty && _selectedBookmarkTitles.isNotEmpty;
      case 'pdf_remove_annotations':
        return _annotationCounts.isNotEmpty && _selectedAnnotationTypes.isNotEmpty;
      case 'pdf_remove_pages':
        return _selectedPages.isNotEmpty &&
            (_pageCount <= 0 || _selectedPages.length < _pageCount);
      case 'pdf_extract_pages':
        return _selectedPages.isNotEmpty;
      case 'pdf_repair':
        return _fixFileStructure ||
            _recoverPages ||
            _fixContent ||
            _fixFormatting;
      case 'pdf_ocr':
        if (_ocrPageRangeMode == 'Custom Range') {
          final maxP = _pageCount > 0 ? _pageCount : 9999;
          return PageRangeParser.parse(_ocrRangeCtrl.text.trim(), maxP)
              .isNotEmpty;
        }
        return true;
      case 'pdf_summarize':
        if (_summaryMode == SummaryMode.custom) {
          return _customSummaryCtrl.text.trim().isNotEmpty;
        }
        return true;
      case 'pdf_compare':
        return _orderedPaths.length >= 2;
      case 'pdf_redact':
        return _selectedRedactValues.isNotEmpty ||
            (_redactCategories.contains('custom') && _redactCustomCtrl.text.trim().isNotEmpty);
      case 'automated_workflows':
        return _workflowSteps.isNotEmpty;
      case 'pdf_alternate_mix':
        if (_mixMode == 'custom_order') {
          return _orderedPaths.length >= 2 && _customMixOrderCtrl.text.trim().isNotEmpty;
        }
        return _orderedPaths.length >= 2;
      case 'pdf_merge':
        return _orderedPaths.length >= 2;
      case 'pdf_organize':
        return _organizePages.any((p) => p['isDeleted'] != true);
      case 'pdf_scan_to_pdf':
        return _scanImagePaths.isNotEmpty;
      case 'pdf_page_numbers':
        if (_pnRangeMode == 'Custom Range') {
          final maxP = _pageCount > 0 ? _pageCount : 9999;
          return PageRangeParser.parse(_pnRangeCtrl.text.trim(), maxP).isNotEmpty;
        }
        return true;
      case 'pdf_watermark':
        if (_wmIsImage) return _wmImagePath != null && File(_wmImagePath!).existsSync();
        return _wmTextCtrl.text.trim().isNotEmpty;
      case 'pdf_edit':
        return false; // Launched via Open Interactive PDF Editor button
      default:
        return true;
    }
  }

  void _submit() {
    final params = <String, dynamic>{};
    switch (widget.toolId) {
      case 'pdf_split_by_size':
        final v = double.tryParse(_sizeController.text.trim()) ?? 0;
        final mult = _sizeUnit == 'MB' ? 1024 * 1024 : 1024;
        params['targetSizeBytes'] = (v * mult).round();
        break;
      case 'pdf_split_by_text':
        params['searchText'] = _textController.text.trim();
        params['matchCase'] = _matchCase;
        break;
      case 'pdf_split_by_bookmarks':
        params['targetLevel'] = _bookmarkLevel;
        params['selectedTitles'] = _selectedBookmarkTitles.toList();
        break;
      case 'pdf_grayscale':
        params['dpi'] = _grayscaleDpi;
        break;
      case 'pdf_resize':
        params['standard'] = _resizeStandard;
        params['orientation'] = _resizeOrientation;
        if (_resizeStandard == 'custom') {
          params['customWidthPt'] = double.tryParse(_customWidthCtrl.text.trim()) ?? 595.0;
          params['customHeightPt'] = double.tryParse(_customHeightCtrl.text.trim()) ?? 842.0;
        }
        break;
      case 'pdf_remove_annotations':
        params['selectedTypes'] = _selectedAnnotationTypes.toList();
        break;
      case 'pdf_deskew':
        params['angleDegrees'] = _deskewAngle;
        params['autoDetect'] = _autoDetectSkew;
        break;
      case 'pdf_remove_pages':
        params['pagesToRemove'] = _selectedPages.toList()..sort();
        break;
      case 'pdf_extract_pages':
        params['pagesToExtract'] = _selectedPages.toList()..sort();
        break;
      case 'pdf_repair':
        params['fixFileStructure'] = _fixFileStructure;
        params['recoverPages'] = _recoverPages;
        params['fixContent'] = _fixContent;
        params['fixFormatting'] = _fixFormatting;
        break;
      case 'pdf_ocr':
        params['language'] = _ocrLanguage;
        params['extractImages'] = _ocrExtractImages;
        params['pageRange'] = _ocrPageRangeMode == 'Custom Range'
            ? _ocrRangeCtrl.text.trim()
            : 'all';
        params['exportFormat'] = _ocrExportFormat;
        break;
      case 'pdf_summarize':
        params['mode'] = _summaryMode.name;
        params['language'] = _summaryLanguage;
        params['summaryLength'] = _summaryLengthApiValue();
        params['exportFormat'] = _summaryExportFormat;
        if (_summaryMode == SummaryMode.custom) {
          params['customInstruction'] = _customSummaryCtrl.text.trim();
        }
        break;
      case 'pdf_redact':
        final targets = <String>{..._selectedRedactValues};
        if (_redactCategories.contains('custom') && _redactCustomCtrl.text.trim().isNotEmpty) {
          for (final kw in _redactCustomCtrl.text.split(RegExp(r'[,\n;]+'))) {
            if (kw.trim().isNotEmpty) targets.add(kw.trim());
          }
        }
        params['targets'] = targets.toList();
        break;
      case 'pdf_alternate_mix':
        params['mixMode'] = _mixMode;
        params['unmatched'] = _unmatchedBehavior;
        if (_mixMode == 'custom_order') {
          params['customOrder'] = _customMixOrderCtrl.text.trim();
        }
        break;
      case 'automated_workflows':
        params['workflowName'] = _workflowNameCtrl.text.trim();
        params['steps'] = _workflowSteps;
        break;
      case 'pdf_organize':
        params['pages'] = _organizePages;
        break;
      case 'pdf_scan_to_pdf':
        params['imagePaths'] = List<String>.from(_scanImagePaths);
        params['fitToA4'] = _scanFitToA4;
        break;
      case 'pdf_page_numbers':
        params['position'] = _pnPosition;
        params['format'] = _pnFormat;
        params['startNumber'] = int.tryParse(_pnStartCtrl.text.trim()) ?? 1;
        params['fontSize'] = _pnFontSize;
        params['colorValue'] = _pnColorValue;
        if (_pnRangeMode == 'Custom Range' && _pageCount > 0) {
          params['pages'] = PageRangeParser.parse(_pnRangeCtrl.text.trim(), _pageCount);
        }
        break;
      case 'pdf_watermark':
        params['isImage'] = _wmIsImage;
        params['imagePath'] = _wmImagePath;
        params['text'] = _wmTextCtrl.text.trim();
        params['fontSize'] = _wmFontSize;
        params['opacity'] = _wmOpacity;
        params['rotation'] = _wmRotation;
        params['position'] = _wmPosition;
        params['colorValue'] = _wmColorValue;
        if (_wmRangeMode == 'Custom Range' && _pageCount > 0) {
          params['pages'] = PageRangeParser.parse(_wmRangeCtrl.text.trim(), _pageCount);
        }
        break;
      case 'pdf_crop':
        params['left'] = _cropLeft;
        params['top'] = _cropTop;
        params['right'] = _cropRight;
        params['bottom'] = _cropBottom;
        if (_cropScope == 'Current Page') {
          params['pages'] = [_currentPreviewPage];
        } else if (_cropScope == 'Selected Pages' && _pageCount > 0) {
          params['pages'] = PageRangeParser.parse(_cropRangeCtrl.text.trim(), _pageCount);
        }
        break;
    }
    widget.onConfirm(params, _orderedPaths);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF09120D) : const Color(0xFFF7FAF8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AiAgentTheme.primaryGreen.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, size: 18, color: AiAgentTheme.primaryGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.toolName} Configuration',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF14231A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_loadingInfo)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AiAgentTheme.primaryGreen),
                ),
              ),
            )
          else
            _buildBody(isDark),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.isProcessing ? null : widget.onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AiAgentTheme.primaryGreen,
                    side: BorderSide(color: AiAgentTheme.primaryGreen.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _canConfirm ? _submit : null,
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                  label: Text(_confirmButtonLabel(), overflow: TextOverflow.ellipsis),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AiAgentTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _confirmButtonLabel() {
    switch (widget.toolId) {
      case 'pdf_remove_pages':
        return 'Remove Pages (${_selectedPages.length})';
      case 'pdf_extract_pages':
        return 'Extract Pages (${_selectedPages.length})';
      case 'pdf_repair':
        return 'Repair PDF';
      case 'pdf_ocr':
        return 'Run OCR';
      case 'pdf_summarize':
        return 'Generate Summary';
      case 'pdf_merge':
        return 'Merge ${_orderedPaths.length} PDFs';
      case 'pdf_organize':
        return 'Apply Changes';
      case 'pdf_scan_to_pdf':
        return 'Generate PDF (${_scanImagePaths.length})';
      case 'pdf_page_numbers':
        return 'Apply Page Numbers';
      case 'pdf_watermark':
        return 'Apply Watermark';
      case 'pdf_crop':
        return 'Apply Crop';
      default:
        return 'Confirm ${widget.toolName}';
    }
  }

  String _summaryLengthApiValue() {
    if (_summaryLength.startsWith('Short')) return 'short';
    if (_summaryLength.startsWith('Long')) return 'long';
    if (_summaryLength == 'Custom') return 'custom';
    return 'medium';
  }

  Future<Uint8List?> _renderPagePng(int zeroIndex, {double dpi = 72}) async {
    if (_pdfBytes == null) return null;
    try {
      await for (final p in Printing.raster(
        _pdfBytes!,
        pages: [zeroIndex],
        dpi: dpi,
      ).timeout(const Duration(seconds: 3))) {
        return await p.toPng();
      }
    } catch (_) {}
    return null;
  }

  Future<Uint8List?> _getThumbFuture(int zeroIndex) => _thumbFutures.putIfAbsent(
        zeroIndex,
        () => _renderPagePng(zeroIndex, dpi: 68),
      );

  Future<Uint8List?> _getPreviewFuture(int zeroIndex) =>
      _previewFutures.putIfAbsent(
        zeroIndex,
        () => _renderPagePng(zeroIndex, dpi: 120),
      );

  Future<void> _showPageZoomPreview(int zeroIndex) async {
    if (_pdfBytes == null) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Page ${zeroIndex + 1} / $_pageCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            Flexible(
              child: FutureBuilder<Uint8List?>(
                future: _renderPagePng(zeroIndex, dpi: 150),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(
                        color: AiAgentTheme.primaryGreen,
                      ),
                    );
                  }
                  if (snap.data == null) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Page preview unavailable.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    );
                  }
                  return InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(snap.data!, fit: BoxFit.contain),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    switch (widget.toolId) {
      case 'pdf_remove_pages':
        return _buildRemovePagesBody(isDark);
      case 'pdf_extract_pages':
        return _buildExtractPagesBody(isDark);
      case 'pdf_repair':
        return _buildRepairPdfBody(isDark);
      case 'pdf_ocr':
        return _buildOcrPdfBody(isDark);
      case 'pdf_merge':
        return _buildMergePdfBody(isDark);
      case 'pdf_organize':
        return _buildOrganizePdfBody(isDark);
      case 'pdf_scan_to_pdf':
        return _buildScanToPdfBody(isDark);
      case 'pdf_page_numbers':
        return _buildPageNumbersBody(isDark);
      case 'pdf_watermark':
        return _buildWatermarkBody(isDark);
      case 'pdf_crop':
        return _buildCropPdfBody(isDark);
      case 'pdf_edit':
        return _buildEditPdfBody(isDark);
      case 'pdf_split_by_size':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Original size: ${FileUtils.formatBytes(widget.originalSizeBytes)} • $_pageCount pages',
              style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _sizeController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Max size per part',
                      isDense: true,
                      filled: true,
                      fillColor: isDark ? const Color(0xFF14231A) : Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('KB'),
                  selected: _sizeUnit == 'KB',
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _sizeUnit == 'KB' ? Colors.white : null),
                  onSelected: (_) => setState(() => _sizeUnit = 'KB'),
                ),
                const SizedBox(width: 4),
                ChoiceChip(
                  label: const Text('MB'),
                  selected: _sizeUnit == 'MB',
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _sizeUnit == 'MB' ? Colors.white : null),
                  onSelected: (_) => setState(() => _sizeUnit = 'MB'),
                ),
              ],
            ),
          ],
        );

      case 'pdf_split_by_text':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    onChanged: (_) => setState(() => _textSearched = false),
                    decoration: InputDecoration(
                      labelText: 'Split keyword or phrase',
                      isDense: true,
                      filled: true,
                      fillColor: isDark ? const Color(0xFF14231A) : Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _detectTextMatches,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AiAgentTheme.primaryGreen,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Detect'),
                ),
              ],
            ),
            if (_textSearched) ...[
              const SizedBox(height: 8),
              Text(
                _textMatches.isEmpty
                    ? 'Text "${_textController.text.trim()}" was not found in this PDF.'
                    : 'Found ${_textMatches.length} boundary page(s): ${_textMatches.map((m) => "p.${m.pageNumber}").join(", ")}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textMatches.isEmpty ? Colors.redAccent : AiAgentTheme.primaryGreen,
                ),
              ),
            ],
          ],
        );

      case 'pdf_split_in_half':
        final firstHalf = (_pageCount / 2).ceil();
        final secondHalf = _pageCount - firstHalf;
        return Text(
          _pageCount < 2
              ? 'This PDF only has $_pageCount page and cannot be split in half.'
              : 'Total pages: $_pageCount\nPart 1: Pages 1–$firstHalf ($firstHalf pages)\nPart 2: Pages ${firstHalf + 1}–$_pageCount ($secondHalf pages)',
          style: TextStyle(
            fontSize: 12.5,
            color: _pageCount < 2
                ? Colors.redAccent
                : (isDark ? Colors.white70 : const Color(0xFF1E293B)),
          ),
        );

      case 'pdf_split_by_bookmarks':
        if (_bookmarks.isEmpty) {
          return const Text(
            'This PDF contains no embedded bookmarks or outline entries.',
            style: TextStyle(fontSize: 12.5, color: Colors.redAccent, fontWeight: FontWeight.w600),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Found ${_bookmarks.length} bookmark(s). Select bookmarks to split on:',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _bookmarks.take(12).map((b) {
                final sel = _selectedBookmarkTitles.contains(b.title);
                return FilterChip(
                  label: Text('${b.title} (p.${b.pageNumber})', style: const TextStyle(fontSize: 11)),
                  selected: sel,
                  selectedColor: AiAgentTheme.primaryGreen.withValues(alpha: 0.25),
                  onSelected: (v) => setState(() {
                    if (v) {
                      _selectedBookmarkTitles.add(b.title);
                    } else {
                      _selectedBookmarkTitles.remove(b.title);
                    }
                  }),
                );
              }).toList(),
            ),
          ],
        );

      case 'pdf_extract_images':
        return Text(
          'Scan "$_pageCount" page(s) of "${widget.fileName}" for embedded images with individual previews and ZIP download.',
          style: const TextStyle(fontSize: 12.5),
        );

      case 'pdf_grayscale':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Convert all $_pageCount page(s) of "${widget.fileName}" to monochrome grayscale.',
                style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [100, 150, 200].map((dpi) {
                return ChoiceChip(
                  label: Text('$dpi DPI'),
                  selected: _grayscaleDpi == dpi,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _grayscaleDpi == dpi ? Colors.white : null),
                  onSelected: (_) => setState(() => _grayscaleDpi = dpi),
                );
              }).toList(),
            ),
          ],
        );

      case 'pdf_resize':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ['a3', 'a4', 'a5', 'letter', 'legal', 'custom'].map((std) {
                return ChoiceChip(
                  label: Text(std.toUpperCase(), style: const TextStyle(fontSize: 11.5)),
                  selected: _resizeStandard == std,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _resizeStandard == std ? Colors.white : null),
                  onSelected: (_) => setState(() => _resizeStandard = std),
                );
              }).toList(),
            ),
            if (_resizeStandard == 'custom') ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customWidthCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Width (pt)', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _customHeightCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Height (pt)', isDense: true),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: ['auto', 'portrait', 'landscape'].map((o) {
                return ChoiceChip(
                  label: Text(o[0].toUpperCase() + o.substring(1), style: const TextStyle(fontSize: 11.5)),
                  selected: _resizeOrientation == o,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _resizeOrientation == o ? Colors.white : null),
                  onSelected: (_) => setState(() => _resizeOrientation = o),
                );
              }).toList(),
            ),
          ],
        );

      case 'pdf_remove_annotations':
        if (_annotationCounts.isEmpty) {
          return const Text(
            'No annotations were detected in this PDF.',
            style: TextStyle(fontSize: 12.5, color: Colors.redAccent, fontWeight: FontWeight.w600),
          );
        }
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _annotationCounts.entries.map((e) {
            final sel = _selectedAnnotationTypes.contains(e.key);
            return FilterChip(
              label: Text('${e.key} (${e.value})', style: const TextStyle(fontSize: 11.5)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen.withValues(alpha: 0.25),
              onSelected: (v) => setState(() {
                if (v) {
                  _selectedAnnotationTypes.add(e.key);
                } else {
                  _selectedAnnotationTypes.remove(e.key);
                }
              }),
            );
          }).toList(),
        );

      case 'pdf_deskew':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Detected skew angle: ${_deskewAngle.toStringAsFixed(1)}° ($_pageCount pages)',
                style: const TextStyle(fontSize: 12)),
            Slider(
              value: _deskewAngle.clamp(-10.0, 10.0),
              min: -10.0,
              max: 10.0,
              divisions: 40,
              activeColor: AiAgentTheme.primaryGreen,
              label: '${_deskewAngle.toStringAsFixed(1)}°',
              onChanged: (v) => setState(() {
                _deskewAngle = v;
                _autoDetectSkew = false;
              }),
            ),
          ],
        );

      case 'pdf_summarize':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: SummaryMode.values.map((m) {
                return ChoiceChip(
                  label: Text(m.label, style: const TextStyle(fontSize: 11)),
                  selected: _summaryMode == m,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: _summaryMode == m ? Colors.white : null),
                  onSelected: (_) => setState(() => _summaryMode = m),
                );
              }).toList(),
            ),
            if (_summaryMode == SummaryMode.custom) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _customSummaryCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Custom summary instruction',
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _summaryLength,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Summary length', isDense: true),
              items: const [
                'Short (≈ 2–4 points)',
                'Medium (≈ 5–8 points)',
                'Long (≈ 10–15 points)',
                'Custom',
              ].map((l) => DropdownMenuItem(value: l, child: Text(l, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _summaryLength = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _summaryLanguage,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Summary language', isDense: true),
              items: const [
                'Auto Detect',
                'English',
                'Tamil',
                'Hindi',
                'Telugu',
                'Malayalam',
                'Kannada',
                'French',
                'German',
                'Spanish',
                'Arabic',
                'Bengali',
                'Marathi',
                'Gujarati',
                'Chinese',
                'Japanese',
              ].map((l) => DropdownMenuItem(value: l, child: Text(l, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _summaryLanguage = v);
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                ('txt', 'TXT'),
                ('md', 'Markdown (.md)'),
                ('pdf', 'PDF (.pdf)'),
              ].map((fmt) {
                final sel = _summaryExportFormat == fmt.$1;
                return ChoiceChip(
                  label: Text(fmt.$2, style: const TextStyle(fontSize: 11)),
                  selected: sel,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: sel ? Colors.white : null),
                  onSelected: (_) => setState(() => _summaryExportFormat = fmt.$1),
                );
              }).toList(),
            ),
          ],
        );

      case 'pdf_compare':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < _orderedPaths.length && i < 2; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AiAgentTheme.primaryGreen.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.picture_as_pdf_rounded, size: 18, color: Colors.redAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'V${i + 1}: ${_orderedPaths[i].split(RegExp(r'[/\\]')).last}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${FileUtils.formatBytes(_fileSizes[_orderedPaths[i]] ?? 0)} • ${_filePageCounts[_orderedPaths[i]] ?? "?"} pages',
                            style: TextStyle(
                              fontSize: 11,
                              color: AiAgentTheme.secondaryText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (_orderedPaths.length >= 2)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    final first = _orderedPaths.removeAt(0);
                    _orderedPaths.insert(1, first);
                  }),
                  icon: const Icon(Icons.swap_vert_rounded, size: 16),
                  label: const Text('Swap V1 / V2', style: TextStyle(fontSize: 12)),
                ),
              ),
          ],
        );

      case 'pdf_redact':
        const catLabels = {
          'personal': 'Personal Information (Name, Address, Phone)',
          'email': 'Email Addresses',
          'id_numbers': 'ID Numbers (Aadhaar, PAN, SSN)',
          'bank_card': 'Bank / Card Details',
          'custom': 'Custom Text / Keywords',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select What to Redact:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            ...catLabels.entries.map((e) {
              final checked = _redactCategories.contains(e.key);
              return CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AiAgentTheme.primaryGreen,
                title: Text(e.value, style: const TextStyle(fontSize: 12)),
                value: checked,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _redactCategories.add(e.key);
                  } else {
                    _redactCategories.remove(e.key);
                  }
                }),
              );
            }),
            if (_redactCategories.contains('custom')) ...[
              TextField(
                controller: _redactCustomCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Custom words or phrases (comma-separated)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _scanSensitiveInfo,
                icon: const Icon(Icons.search_rounded, size: 16),
                label: const Text('Scan PDF for Sensitive Items', style: TextStyle(fontSize: 12)),
              ),
            ),
            if (_redactScanned) ...[
              const SizedBox(height: 6),
              if (_detectedSensitiveItems.isEmpty)
                const Text(
                  'No matching PII patterns detected automatically. You can still enter custom keywords above.',
                  style: TextStyle(fontSize: 11.5, color: Colors.orange),
                )
              else ...[
                Text(
                  'Detected ${_detectedSensitiveItems.length} item(s) — select to permanently redact:',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                ..._detectedSensitiveItems.map((item) {
                  final val = item['value']!;
                  final sel = _selectedRedactValues.contains(val);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: AiAgentTheme.primaryGreen,
                    title: Text('${item['category']}: ${item['masked']}', style: const TextStyle(fontSize: 11.5)),
                    value: sel,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selectedRedactValues.add(val);
                      } else {
                        _selectedRedactValues.remove(val);
                      }
                    }),
                  );
                }),
              ],
            ],
          ],
        );

      case 'pdf_alternate_mix':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < _orderedPaths.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${i + 1}. ${_orderedPaths[i].split(RegExp(r'[/\\]')).last} (${_filePageCounts[_orderedPaths[i]] ?? "?"} pages)',
                  style: const TextStyle(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_upward, size: 16),
                      onPressed: i == 0
                          ? null
                          : () => setState(() {
                                final item = _orderedPaths.removeAt(i);
                                _orderedPaths.insert(i - 1, item);
                              }),
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_downward, size: 16),
                      onPressed: i == _orderedPaths.length - 1
                          ? null
                          : () => setState(() {
                                final item = _orderedPaths.removeAt(i);
                                _orderedPaths.insert(i + 1, item);
                              }),
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ('interleave', 'Alternate (A1, B1...)'),
                ('reverse_interleave', 'Reverse Alternate'),
                ('odd_even', 'Odd / Even'),
                ('custom_order', 'Mix / Custom Order'),
              ].map((m) {
                final sel = _mixMode == m.$1;
                return ChoiceChip(
                  label: Text(m.$2, style: const TextStyle(fontSize: 11)),
                  selected: sel,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: sel ? Colors.white : null),
                  onSelected: (_) => setState(() => _mixMode = m.$1),
                );
              }).toList(),
            ),
            if (_mixMode == 'custom_order') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _customMixOrderCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Custom page order (e.g. A1, A3, B1, B2, A2)',
                  isDense: true,
                ),
              ),
            ] else if (_orderedPaths.length >= 2) ...[
              const SizedBox(height: 8),
              Text(
                'Preview: ${AlternateMixEngine.previewSequence(countA: _filePageCounts[_orderedPaths[0]] ?? 2, countB: _filePageCounts[_orderedPaths[1]] ?? 2, oddEven: _mixMode == 'odd_even').take(6).join(', ')}...',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AiAgentTheme.secondaryText(context),
                ),
              ),
            ],
          ],
        );

      case 'automated_workflows':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ('scan_process', 'Scan & Process'),
                ('prepare_document', 'Prepare Document'),
                ('convert_share', 'Convert & Share'),
                ('custom', 'Custom Workflow'),
              ].map((tpl) {
                final sel = _workflowTemplate == tpl.$1;
                return ChoiceChip(
                  label: Text(tpl.$2, style: const TextStyle(fontSize: 11)),
                  selected: sel,
                  selectedColor: AiAgentTheme.primaryGreen,
                  labelStyle: TextStyle(color: sel ? Colors.white : null),
                  onSelected: (_) => setState(() => _applyWorkflowTemplate(tpl.$1)),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _workflowNameCtrl,
              decoration: const InputDecoration(labelText: 'Workflow Name', isDense: true),
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < _workflowSteps.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${i + 1}. ${_workflowSteps[i]['toolName']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_upward, size: 15),
                      onPressed: i == 0
                          ? null
                          : () => setState(() {
                                final item = _workflowSteps.removeAt(i);
                                _workflowSteps.insert(i - 1, item);
                              }),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                      onPressed: () => setState(() => _workflowSteps.removeAt(i)),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _nextStepToolId,
                    isExpanded: true,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Add operation', isDense: true),
                    items: _workflowSupportedTools.entries
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _nextStepToolId = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => setState(() {
                    _workflowSteps.add({
                      'toolId': _nextStepToolId,
                      'toolName': _workflowSupportedTools[_nextStepToolId] ?? _nextStepToolId,
                      'params': <String, dynamic>{},
                    });
                  }),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AiAgentTheme.primaryGreen,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        );

      default:
        return Text('Ready to run ${widget.toolName} on "${widget.fileName}".');
    }
  }

  Widget _buildRemovePagesBody(bool isDark) {
    final allSelected = _pageCount > 0 && _selectedPages.length >= _pageCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${widget.fileName} • $_pageCount pages • ${FileUtils.formatBytes(widget.originalSizeBytes)}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_pageCount > 1)
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  setState(() {
                    if (_selectedPages.isNotEmpty) {
                      _selectedPages.clear();
                    } else {
                      _selectedPages.addAll(
                        List.generate(_pageCount - 1, (i) => i + 1),
                      );
                    }
                  });
                },
                child: Text(
                  _selectedPages.isNotEmpty ? 'Deselect All' : 'Select All-1',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AiAgentTheme.primaryGreen,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (_pageCount <= 0)
          const Text(
            'Could not read page count from this PDF.',
            style: TextStyle(fontSize: 12, color: Colors.redAccent),
          )
        else
          SizedBox(
            height: 215,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.76,
              ),
              itemCount: _pageCount,
              itemBuilder: (_, idx) {
                final pageNum = idx + 1;
                final sel = _selectedPages.contains(pageNum);
                return GestureDetector(
                  onTap: () => setState(() {
                    if (sel) {
                      _selectedPages.remove(pageNum);
                    } else {
                      _selectedPages.add(pageNum);
                    }
                  }),
                  onLongPress: () => _showPageZoomPreview(idx),
                  child: Container(
                    decoration: BoxDecoration(
                      color: sel
                          ? AiAgentTheme.primaryGreen.withValues(alpha: 0.14)
                          : (isDark ? const Color(0xFF101D15) : Colors.white),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: sel
                            ? AiAgentTheme.primaryGreen
                            : AiAgentTheme.border(context),
                        width: sel ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      color: Colors.white,
                                      child: FutureBuilder<Uint8List?>(
                                        future: _getThumbFuture(idx),
                                        builder: (_, snap) {
                                          if (snap.hasData &&
                                              snap.data != null) {
                                            return Image.memory(
                                              snap.data!,
                                              fit: BoxFit.cover,
                                              gaplessPlayback: true,
                                            );
                                          }
                                          return const Center(
                                            child: Icon(
                                              Icons.description_outlined,
                                              size: 20,
                                              color: Colors.grey,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? AiAgentTheme.primaryGreen
                                        : Colors.white.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: sel
                                          ? AiAgentTheme.primaryGreen
                                          : Colors.black54,
                                    ),
                                  ),
                                  child: sel
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                              Positioned(
                                bottom: 6,
                                left: 6,
                                child: InkWell(
                                  onTap: () => _showPageZoomPreview(idx),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Icon(
                                      Icons.zoom_in_rounded,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            '$pageNum',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  sel ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        if (allSelected)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Cannot remove all pages. Keep at least 1 page.',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.redAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildExtractPagesBody(bool isDark) {
    if (_pageCount <= 0) {
      return const Text(
        'Could not read pages from this PDF.',
        style: TextStyle(fontSize: 12, color: Colors.redAccent),
      );
    }
    final safePage = _currentPreviewPage.clamp(1, _pageCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${widget.fileName} • $_pageCount pages',
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_selectedPages.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() => _selectedPages.clear()),
                child: const Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AiAgentTheme.primaryGreen,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 138,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF101D15) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AiAgentTheme.border(context)),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              GestureDetector(
                onTap: () => _showPageZoomPreview(safePage - 1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: AspectRatio(
                      aspectRatio: 0.72,
                      child: Container(
                        color: Colors.white,
                        child: FutureBuilder<Uint8List?>(
                          future: _getPreviewFuture(safePage - 1),
                          builder: (_, snap) {
                            if (snap.hasData && snap.data != null) {
                              return Image.memory(
                                snap.data!,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              );
                            }
                            return const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AiAgentTheme.primaryGreen,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 6,
                child: IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: safePage > 1
                      ? () => setState(() => _currentPreviewPage = safePage - 1)
                      : null,
                ),
              ),
              Positioned(
                right: 6,
                child: IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: safePage < _pageCount
                      ? () => setState(() => _currentPreviewPage = safePage + 1)
                      : null,
                ),
              ),
              Positioned(
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$safePage / $_pageCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 112,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 0.7,
            ),
            itemCount: _pageCount,
            itemBuilder: (_, idx) {
              final pageNum = idx + 1;
              final sel = _selectedPages.contains(pageNum);
              return GestureDetector(
                onTap: () => setState(() {
                  _currentPreviewPage = pageNum;
                  if (sel) {
                    _selectedPages.remove(pageNum);
                  } else {
                    _selectedPages.add(pageNum);
                  }
                }),
                child: Container(
                  decoration: BoxDecoration(
                    color: sel
                        ? AiAgentTheme.primaryGreen.withValues(alpha: 0.14)
                        : (isDark ? const Color(0xFF101D15) : Colors.white),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: sel
                          ? AiAgentTheme.primaryGreen
                          : AiAgentTheme.border(context),
                      width: sel ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    color: Colors.white,
                                    child: FutureBuilder<Uint8List?>(
                                      future: _getThumbFuture(idx),
                                      builder: (_, snap) {
                                        if (snap.hasData && snap.data != null) {
                                          return Image.memory(
                                            snap.data!,
                                            fit: BoxFit.cover,
                                            gaplessPlayback: true,
                                          );
                                        }
                                        return const Center(
                                          child: Icon(
                                            Icons.description_outlined,
                                            size: 14,
                                            color: Colors.grey,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (sel)
                              const Positioned(
                                top: 2,
                                right: 2,
                                child: CircleAvatar(
                                  radius: 7,
                                  backgroundColor: AiAgentTheme.primaryGreen,
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        '$pageNum',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRepairPdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.fileName} • ${FileUtils.formatBytes(widget.originalSizeBytes)}${_pageCount > 0 ? " • $_pageCount pages" : ""}',
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AiAgentTheme.primaryGreen,
          title: const Text('Fix File Structure', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          subtitle: const Text('Repair corrupted headers, EOF & cross-refs', style: TextStyle(fontSize: 11)),
          value: _fixFileStructure,
          onChanged: (v) => setState(() => _fixFileStructure = v ?? true),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AiAgentTheme.primaryGreen,
          title: const Text('Recover Pages', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          subtitle: const Text('Restore readable pages from damaged tree', style: TextStyle(fontSize: 11)),
          value: _recoverPages,
          onChanged: (v) => setState(() => _recoverPages = v ?? false),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AiAgentTheme.primaryGreen,
          title: const Text('Fix Content', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          subtitle: const Text('Recover intact text & image objects where present', style: TextStyle(fontSize: 11)),
          value: _fixContent,
          onChanged: (v) => setState(() => _fixContent = v ?? false),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AiAgentTheme.primaryGreen,
          title: const Text('Fix Formatting', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          subtitle: const Text('Normalize page layout during re-serialization', style: TextStyle(fontSize: 11)),
          value: _fixFormatting,
          onChanged: (v) => setState(() => _fixFormatting = v ?? false),
        ),
      ],
    );
  }

  Widget _buildOcrPdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Extract Text (Editable)', style: TextStyle(fontSize: 11)),
              selected: !_ocrExtractImages,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: !_ocrExtractImages ? Colors.white : null),
              onSelected: (_) => setState(() => _ocrExtractImages = false),
            ),
            ChoiceChip(
              label: const Text('Extract Text + Images', style: TextStyle(fontSize: 11)),
              selected: _ocrExtractImages,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: _ocrExtractImages ? Colors.white : null),
              onSelected: (_) => setState(() => _ocrExtractImages = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _ocrLanguage,
          isExpanded: true,
          isDense: true,
          decoration: const InputDecoration(labelText: 'Document language', isDense: true),
          items: const [
            'Auto Detect',
            'English',
            'Hindi',
            'Tamil',
            'Spanish',
            'French',
            'German',
            'Chinese',
            'Japanese',
            'Korean',
          ].map((l) => DropdownMenuItem(value: l, child: Text(l, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) {
            if (v != null) setState(() => _ocrLanguage = v);
          },
        ),
        if (_ocrLanguage == 'Tamil')
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Note: Digital Tamil text is extracted natively; scanned Tamil pages are not supported by the on-device ML Kit OCR engine.',
              style: TextStyle(fontSize: 11, color: Colors.orange),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: ['All Pages', 'Custom Range'].map((mode) {
            final sel = _ocrPageRangeMode == mode;
            return ChoiceChip(
              label: Text(mode, style: const TextStyle(fontSize: 11)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _ocrPageRangeMode = mode),
            );
          }).toList(),
        ),
        if (_ocrPageRangeMode == 'Custom Range') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _ocrRangeCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Page range (1-${_pageCount > 0 ? _pageCount : "?"})',
              hintText: 'e.g. 1-3, 5',
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            ('txt', 'TXT'),
            ('docx', 'DOCX'),
            ('pdf', 'Searchable PDF'),
          ].map((fmt) {
            final sel = _ocrExportFormat == fmt.$1;
            return ChoiceChip(
              label: Text(fmt.$2, style: const TextStyle(fontSize: 11)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _ocrExportFormat = fmt.$1),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildMergePdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Reorder or remove PDFs below (${_orderedPaths.length} selected):',
          style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < _orderedPaths.length; i++)
          Builder(builder: (_) {
            final path = _orderedPaths[i];
            final name = path.split(RegExp(r'[/\\]')).last;
            final size = _fileSizes[path] ?? (File(path).existsSync() ? File(path).lengthSync() : 0);
            final pages = _filePageCounts[path];
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF14231A) : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AiAgentTheme.primaryGreen.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AiAgentTheme.primaryGreen)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text(
                          '${FileUtils.formatBytes(size)}${pages != null ? " • $pages pages" : ""}',
                          style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: i > 0 ? () => setState(() {
                      final item = _orderedPaths.removeAt(i);
                      _orderedPaths.insert(i - 1, item);
                    }) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: i < _orderedPaths.length - 1 ? () => setState(() {
                      final item = _orderedPaths.removeAt(i);
                      _orderedPaths.insert(i + 1, item);
                    }) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16, color: Colors.redAccent),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: _orderedPaths.length > 2 ? () => setState(() => _orderedPaths.removeAt(i)) : null,
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildOrganizePdfBody(bool isDark) {
    final activeCount = _organizePages.where((p) => p['isDeleted'] != true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.fileName} • $activeCount/${_organizePages.length} active pages',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : const Color(0xFF334155)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 185,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _organizePages.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex -= 1;
                final item = _organizePages.removeAt(oldIndex);
                _organizePages.insert(newIndex, item);
              });
            },
            itemBuilder: (_, idx) {
              final item = _organizePages[idx];
              final origIdx = (item['originalPageIndex'] as num).toInt();
              final rot = (item['rotation'] as num?)?.toInt() ?? 0;
              final deleted = item['isDeleted'] == true;
              return Container(
                key: ValueKey(item['id']),
                width: 112,
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: deleted
                      ? Colors.red.withValues(alpha: 0.08)
                      : (isDark ? const Color(0xFF14231A) : Colors.white),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: deleted ? Colors.redAccent : AiAgentTheme.primaryGreen.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showPageZoomPreview(origIdx),
                        child: Opacity(
                          opacity: deleted ? 0.35 : 1.0,
                          child: RotatedBox(
                            quarterTurns: (rot ~/ 90) % 4,
                            child: FutureBuilder<Uint8List?>(
                              future: _getThumbFuture(origIdx),
                              builder: (_, snap) {
                                if (snap.hasData && snap.data != null) {
                                  return Image.memory(snap.data!, fit: BoxFit.contain);
                                }
                                return const Center(child: Icon(Icons.picture_as_pdf_rounded, size: 28, color: AiAgentTheme.primaryGreen));
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Page ${origIdx + 1}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        InkWell(
                          onTap: () => setState(() => item['rotation'] = (rot + 90) % 360),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.rotate_right_rounded, size: 16, color: AiAgentTheme.primaryGreen),
                          ),
                        ),
                        InkWell(
                          onTap: () => setState(() => item['isDeleted'] = !deleted),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              deleted ? Icons.restore_from_trash_rounded : Icons.delete_outline_rounded,
                              size: 16,
                              color: deleted ? AiAgentTheme.primaryGreen : Colors.redAccent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Long-press and drag pages to reorder, tap rotate or delete.',
          style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.black54),
        ),
      ],
    );
  }

  Future<void> _pickScanImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      if (source == ImageSource.camera) {
        final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
        if (photo != null && mounted) {
          setState(() {
            _scanImagePaths.add(photo.path);
            _scanStatusMessage = null;
          });
        }
      } else {
        final imgs = await picker.pickMultiImage(imageQuality: 85);
        if (imgs.isNotEmpty && mounted) {
          setState(() {
            _scanImagePaths.addAll(imgs.map((e) => e.path));
            _scanStatusMessage = null;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanStatusMessage = 'Camera/gallery access denied or unavailable: $e';
        });
      }
    }
  }

  Future<void> _openFullScanner() async {
    final resultPath = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const ScanToPdfScreen(returnResultToChat: true),
      ),
    );
    if (resultPath != null && resultPath.isNotEmpty && File(resultPath).existsSync()) {
      widget.onConfirm({'generatedFilePath': resultPath}, [resultPath]);
    }
  }

  Widget _buildScanToPdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ElevatedButton.icon(
              onPressed: () => _pickScanImage(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_rounded, size: 15),
              label: const Text('Camera Scan', style: TextStyle(fontSize: 11.5)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AiAgentTheme.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _pickScanImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined, size: 15),
              label: const Text('Gallery', style: TextStyle(fontSize: 11.5)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AiAgentTheme.primaryGreen,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _openFullScanner,
              icon: const Icon(Icons.document_scanner_rounded, size: 15),
              label: const Text('Full Scanner', style: TextStyle(fontSize: 11.5)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AiAgentTheme.primaryGreen,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ],
        ),
        if (_scanStatusMessage != null) ...[
          const SizedBox(height: 6),
          Text(_scanStatusMessage!, style: const TextStyle(fontSize: 11, color: Colors.redAccent)),
        ],
        if (_scanImagePaths.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _scanImagePaths.length,
              itemBuilder: (_, idx) {
                final p = _scanImagePaths[idx];
                return Container(
                  width: 84,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AiAgentTheme.primaryGreen.withValues(alpha: 0.4)),
                  ),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Image.file(File(p), fit: BoxFit.cover, width: 84, height: 110),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: InkWell(
                          onTap: () => setState(() => _scanImagePaths.removeAt(idx)),
                          child: Container(
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            padding: const EdgeInsets.all(3),
                            child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeColor: AiAgentTheme.primaryGreen,
            title: const Text('Fit scanned pages to A4', style: TextStyle(fontSize: 11.5)),
            value: _scanFitToA4,
            onChanged: (v) => setState(() => _scanFitToA4 = v ?? true),
          ),
        ],
      ],
    );
  }

  Widget _buildPageNumbersBody(bool isDark) {
    final previewNum = _pnFormat
        .replaceAll('{n}', (int.tryParse(_pnStartCtrl.text.trim()) ?? 1).toString())
        .replaceAll('{total}', (_pageCount > 0 ? _pageCount : 1).toString());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.fileName} • ${FileUtils.formatBytes(widget.originalSizeBytes)} • $_pageCount pages',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white70 : const Color(0xFF475569)),
        ),
        const SizedBox(height: 8),
        if (_pdfBytes != null && _pageCount > 0)
          SizedBox(
            height: 130,
            child: Center(
              child: FutureBuilder<Uint8List?>(
                future: _getPreviewFuture(_currentPreviewPage - 1),
                builder: (_, snap) {
                  if (snap.hasData && snap.data != null) {
                    return Stack(
                      children: [
                        Image.memory(snap.data!, fit: BoxFit.contain),
                        Positioned.fill(
                          child: Align(
                            alignment: _pnPosition == 'topLeft'
                                ? Alignment.topLeft
                                : _pnPosition == 'topCenter'
                                    ? Alignment.topCenter
                                    : _pnPosition == 'topRight'
                                        ? Alignment.topRight
                                        : _pnPosition == 'bottomLeft'
                                            ? Alignment.bottomLeft
                                            : _pnPosition == 'bottomRight'
                                                ? Alignment.bottomRight
                                                : Alignment.bottomCenter,
                            child: Container(
                              margin: const EdgeInsets.all(6),
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                previewNum,
                                style: TextStyle(
                                  fontSize: (_pnFontSize * 0.7).clamp(8, 14),
                                  fontWeight: FontWeight.w700,
                                  color: Color(_pnColorValue),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  return const Icon(Icons.picture_as_pdf_rounded, size: 40, color: AiAgentTheme.primaryGreen);
                },
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pnStartCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Start #', isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                value: _pnFormat,
                isDense: true,
                decoration: const InputDecoration(labelText: 'Format', isDense: true),
                items: const [
                  DropdownMenuItem(value: '{n}', child: Text('1, 2, 3')),
                  DropdownMenuItem(value: 'Page {n}', child: Text('Page 1')),
                  DropdownMenuItem(value: 'Page {n} of {total}', child: Text('Page 1 of N')),
                  DropdownMenuItem(value: '{n}/{total}', child: Text('1/N')),
                ],
                onChanged: (v) => setState(() => _pnFormat = v ?? _pnFormat),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            ('topLeft', 'Top Left'),
            ('topCenter', 'Top Center'),
            ('topRight', 'Top Right'),
            ('bottomLeft', 'Bottom Left'),
            ('bottomCenter', 'Bottom Center'),
            ('bottomRight', 'Bottom Right'),
          ].map((pos) {
            final sel = _pnPosition == pos.$1;
            return ChoiceChip(
              label: Text(pos.$2, style: const TextStyle(fontSize: 10.5)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _pnPosition = pos.$1),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('Font ${_pnFontSize.round()}pt', style: const TextStyle(fontSize: 11.5)),
            Expanded(
              child: Slider(
                value: _pnFontSize,
                min: 8,
                max: 24,
                divisions: 16,
                activeColor: AiAgentTheme.primaryGreen,
                onChanged: (v) => setState(() => _pnFontSize = v),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            ('All Pages', 'All Pages'),
            ('Custom Range', 'Custom Range'),
          ].map((m) {
            final sel = _pnRangeMode == m.$1;
            return ChoiceChip(
              label: Text(m.$2, style: const TextStyle(fontSize: 11)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _pnRangeMode = m.$1),
            );
          }).toList(),
        ),
        if (_pnRangeMode == 'Custom Range') ...[
          const SizedBox(height: 6),
          TextField(
            controller: _pnRangeCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Page range (e.g. 1-5)', isDense: true),
          ),
        ],
      ],
    );
  }

  Widget _buildWatermarkBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_pdfBytes != null && _pageCount > 0)
          SizedBox(
            height: 120,
            child: Center(
              child: FutureBuilder<Uint8List?>(
                future: _getPreviewFuture(0),
                builder: (_, snap) {
                  if (snap.hasData && snap.data != null) {
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.memory(snap.data!, fit: BoxFit.contain),
                        Opacity(
                          opacity: _wmOpacity.clamp(0.1, 1.0),
                          child: Transform.rotate(
                            angle: _wmRotation * 3.14159 / 180.0,
                            child: _wmIsImage && _wmImagePath != null
                                ? Image.file(File(_wmImagePath!), width: 64, height: 64, fit: BoxFit.contain)
                                : Text(
                                    _wmTextCtrl.text.trim().isEmpty ? 'WATERMARK' : _wmTextCtrl.text.trim(),
                                    style: TextStyle(
                                      fontSize: (_wmFontSize * 0.4).clamp(10, 24),
                                      fontWeight: FontWeight.w800,
                                      color: Color(_wmColorValue),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    );
                  }
                  return const Icon(Icons.picture_as_pdf_rounded, size: 40, color: AiAgentTheme.primaryGreen);
                },
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Text Watermark', style: TextStyle(fontSize: 11)),
              selected: !_wmIsImage,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: !_wmIsImage ? Colors.white : null),
              onSelected: (_) => setState(() => _wmIsImage = false),
            ),
            ChoiceChip(
              label: const Text('Image Watermark', style: TextStyle(fontSize: 11)),
              selected: _wmIsImage,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: _wmIsImage ? Colors.white : null),
              onSelected: (_) => setState(() => _wmIsImage = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!_wmIsImage)
          TextField(
            controller: _wmTextCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Watermark text', isDense: true),
          )
        else
          OutlinedButton.icon(
            onPressed: () async {
              final img = await ImagePicker().pickImage(source: ImageSource.gallery);
              if (img != null && mounted) setState(() => _wmImagePath = img.path);
            },
            icon: const Icon(Icons.image_outlined, size: 16),
            label: Text(_wmImagePath != null ? _wmImagePath!.split(RegExp(r'[/\\]')).last : 'Select Watermark Image'),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('Opacity ${(_wmOpacity * 100).round()}%', style: const TextStyle(fontSize: 11)),
            Expanded(
              child: Slider(
                value: _wmOpacity,
                min: 0.1,
                max: 1.0,
                divisions: 9,
                activeColor: AiAgentTheme.primaryGreen,
                onChanged: (v) => setState(() => _wmOpacity = v),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            (-45.0, '-45°'),
            (0.0, '0°'),
            (45.0, '45°'),
          ].map((r) {
            final sel = _wmRotation == r.$1;
            return ChoiceChip(
              label: Text(r.$2, style: const TextStyle(fontSize: 11)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _wmRotation = r.$1),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCropPdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_pdfBytes != null && _pageCount > 0) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Page $_currentPreviewPage of $_pageCount', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    onPressed: _currentPreviewPage > 1 ? () => setState(() => _currentPreviewPage--) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    onPressed: _currentPreviewPage < _pageCount ? () => setState(() => _currentPreviewPage++) : null,
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _cropLeft = 0;
                      _cropTop = 0;
                      _cropRight = 0;
                      _cropBottom = 0;
                    }),
                    child: const Text('Reset', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(
            height: 130,
            child: Center(
              child: FutureBuilder<Uint8List?>(
                future: _getPreviewFuture(_currentPreviewPage - 1),
                builder: (_, snap) {
                  if (snap.hasData && snap.data != null) {
                    return Container(
                      decoration: BoxDecoration(border: Border.all(color: AiAgentTheme.primaryGreen, width: 1.5)),
                      padding: EdgeInsets.fromLTRB(
                        (_cropLeft * 0.12).clamp(0, 24),
                        (_cropTop * 0.12).clamp(0, 24),
                        (_cropRight * 0.12).clamp(0, 24),
                        (_cropBottom * 0.12).clamp(0, 24),
                      ),
                      child: Image.memory(snap.data!, fit: BoxFit.contain),
                    );
                  }
                  return const Icon(Icons.crop_rounded, size: 40, color: AiAgentTheme.primaryGreen);
                },
              ),
            ),
          ),
        ],
        for (final entry in [
          ('Left', _cropLeft, (double v) => setState(() => _cropLeft = v)),
          ('Top', _cropTop, (double v) => setState(() => _cropTop = v)),
          ('Right', _cropRight, (double v) => setState(() => _cropRight = v)),
          ('Bottom', _cropBottom, (double v) => setState(() => _cropBottom = v)),
        ])
          Row(
            children: [
              SizedBox(width: 56, child: Text('${entry.$1}: ${entry.$2.round()}', style: const TextStyle(fontSize: 11))),
              Expanded(
                child: Slider(
                  value: entry.$2,
                  min: 0,
                  max: 150,
                  activeColor: AiAgentTheme.primaryGreen,
                  onChanged: entry.$3,
                ),
              ),
            ],
          ),
        Wrap(
          spacing: 6,
          children: ['All Pages', 'Current Page', 'Selected Pages'].map((scope) {
            final sel = _cropScope == scope;
            return ChoiceChip(
              label: Text(scope, style: const TextStyle(fontSize: 10.5)),
              selected: sel,
              selectedColor: AiAgentTheme.primaryGreen,
              labelStyle: TextStyle(color: sel ? Colors.white : null),
              onSelected: (_) => setState(() => _cropScope = scope),
            );
          }).toList(),
        ),
        if (_cropScope == 'Selected Pages') ...[
          const SizedBox(height: 6),
          TextField(
            controller: _cropRangeCtrl,
            decoration: const InputDecoration(labelText: 'Pages (e.g. 1-3, 5)', isDense: true),
          ),
        ],
      ],
    );
  }

  Widget _buildEditPdfBody(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.fileName} • $_pageCount pages. Add text, images, highlights, and annotations.',
          style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () async {
              final resultPath = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => EditPdfScreen(
                    initialFile: File(widget.filePath),
                    initialFileName: widget.fileName,
                    returnResultToChat: true,
                  ),
                ),
              );
              if (resultPath != null && resultPath.isNotEmpty && File(resultPath).existsSync()) {
                widget.onConfirm({'generatedFilePath': resultPath}, [resultPath]);
              }
            },
            icon: const Icon(Icons.edit_document, size: 17),
            label: const Text('Open Interactive PDF Editor'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AiAgentTheme.primaryGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      ],
    );
  }
}
