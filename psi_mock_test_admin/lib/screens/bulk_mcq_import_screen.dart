import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../admin_data_manager.dart';

class BulkMcqImportScreen extends StatefulWidget {
  const BulkMcqImportScreen({super.key});

  @override
  State<BulkMcqImportScreen> createState() => _BulkMcqImportScreenState();
}

class _BulkMcqImportScreenState extends State<BulkMcqImportScreen> {
  final _adminData = AdminDataManager();
  final _csvCtrl = TextEditingController();

  String? _selectedFileName;
  String _overrideTestId = ''; // Empty = use test_id from CSV
  bool _createMissingTests = false; // Explicit opt-in only

  BulkCsvValidationResult? _validation;
  BulkImportResult? _importResult;

  bool _isImporting = false;
  int _progressCurrent = 0;
  int _progressTotal = 0;
  String _progressStatus = '';

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCsvFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      String content = '';
      if (file.bytes != null) {
        content = utf8.decode(file.bytes!, allowMalformed: true);
      } else if (file.path != null) {
        content = await File(file.path!).readAsString(encoding: utf8);
      }

      if (content.trim().isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(backgroundColor: Colors.red, content: Text('પસંદ કરેલી CSV ફાઈલ ખાલી છે.')),
        );
        return;
      }

      setState(() {
        _selectedFileName = file.name;
        _csvCtrl.text = content;
        _validation = BulkMcqCsvEngine.validateCsv(content);
        _importResult = null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('ફાઈલ વાંચવામાં ક્ષતિ: $e')),
      );
    }
  }

  void _validateCurrentText() {
    final text = _csvCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('કૃપા કરીને CSV ફાઈલ અપલોડ કરો અથવા ડેટા પેસ્ટ કરો.')),
      );
      return;
    }
    setState(() {
      _validation = BulkMcqCsvEngine.validateCsv(text);
      _importResult = null;
    });
  }

  Future<void> _downloadErrorReport(String csvContent, String defaultName) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode('\uFEFF$csvContent'));
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Error Report સેવ કરો',
        fileName: defaultName,
        bytes: bytes,
      );
      if (!mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: const Color(0xFF2E7D32), content: Text('એરર રિપોર્ટ સેવ થયો: $savedPath')),
        );
      } else {
        await Clipboard.setData(ClipboardData(text: csvContent));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('એરર રિપોર્ટ ક્લિપબોર્ડમાં કૉપી થયો! 📋')),
        );
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: csvContent));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('એરર રિપોર્ટ ક્લિપબોર્ડમાં કૉપી થયો! 📋')),
      );
    }
  }

  Future<void> _confirmAndRunImport(List<BulkParsedQuestion> questionsToImport) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Bulk MCQ Import કન્ફર્મ કરો', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(
          'તમે ${questionsToImport.length} માન્ય MCQs Firebase Firestore માં ઇમ્પોર્ટ કરવા જઈ રહ્યા છો.\n\n'
          '• ડુપ્લિકેટ પ્રશ્નો આપમેળે છોડી દેવામાં આવશે.\n'
          '• હાલના પ્રશ્નો ઓવરરાઇટ થશે નહીં.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('રદ કરો')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D253F), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('હા, ઇમ્પોર્ટ કરો'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isImporting = true;
      _progressCurrent = 0;
      _progressTotal = questionsToImport.length;
      _progressStatus = 'ઇમ્પોર્ટ શરૂ થઈ રહ્યું છે...';
    });

    final res = await _adminData.executeBulkCsvImport(
      questions: questionsToImport,
      overrideTestId: _overrideTestId.isNotEmpty ? _overrideTestId : null,
      createMissingMockTests: _createMissingTests,
      onProgress: (cur, tot, status) {
        if (mounted) {
          setState(() {
            _progressCurrent = cur;
            _progressTotal = tot;
            _progressStatus = status;
          });
        }
      },
    );

    await _adminData.loadAllData();

    if (mounted) {
      setState(() {
        _isImporting = false;
        _importResult = res;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final val = _validation;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D253F),
        foregroundColor: Colors.white,
        title: const Text('Bulk MCQ Import (CSV)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy, color: Color(0xFFFFC107)),
            tooltip: '13-કૉલમ CSV સેમ્પલ કૉપી કરો',
            onPressed: () {
              final tpl = BulkMcqCsvEngine.generateSampleTemplate(examId: 'constable');
              Clipboard.setData(ClipboardData(text: tpl));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('13-કૉલમ CSV ટેમ્પલેટ કૉપી થયું! 📋')),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 1. Upload CSV Card
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. Google Sheets માંથી ડાઉનલોડ કરેલી CSV ફાઈલ અપલોડ કરો',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0D253F)),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'કૉલમ: exam_id, test_id, subject, topic, topic_id, question, option_a, option_b, option_c, option_d, correct_answer (0-3), explanation, difficulty',
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D253F),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.upload_file),
                          label: Text(_selectedFileName != null ? 'ફાઈલ: $_selectedFileName' : 'CSV ફાઈલ પસંદ કરો (.csv)'),
                          onPressed: _isImporting ? null : _pickCsvFile,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _isImporting
                            ? null
                            : () {
                                setState(() {
                                  _selectedFileName = 'sample_constable.csv';
                                  _csvCtrl.text = BulkMcqCsvEngine.generateSampleTemplate(examId: 'constable');
                                  _validation = BulkMcqCsvEngine.validateCsv(_csvCtrl.text);
                                  _importResult = null;
                                });
                              },
                        child: const Text('સેમ્પલ', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('અથવા CSV ટેક્સ્ટ અહીં પેસ્ટ/એડિટ કરો', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    children: [
                      TextField(
                        controller: _csvCtrl,
                        maxLines: 6,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: 'exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty',
                        ),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: _isImporting ? null : _validateCurrentText,
                        icon: const Icon(Icons.fact_check, size: 16),
                        label: const Text('ચકાસો અને પ્રિવ્યુ જુઓ (Validate & Preview)'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 10),

          // 2. Mock Test Target Options
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '2. મોક ટેસ્ટ મેપિંગ વિકલ્પ',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0D253F)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _overrideTestId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'લક્ષ્ય મોક ટેસ્ટ (Target Mock Test)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('CSV ફાઈલનું test_id વાપરો (Default)')),
                      ..._adminData.tests.map((t) => DropdownMenuItem<String>(
                            value: t['id'].toString(),
                            child: Text('${t['title']} (${t['id']})', overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: _isImporting ? null : (v) => setState(() => _overrideTestId = v ?? ''),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _createMissingTests,
                    onChanged: _isImporting ? null : (v) => setState(() => _createMissingTests = v ?? false),
                    title: const Text(
                      'જો CSV નો test_id ડેટાબેઝમાં ન હોય તો નવો મોક ટેસ્ટ બનાવો',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Validation Summary & Row-wise Errors
          if (val != null) ...[
            const SizedBox(height: 10),
            Card(
              color: val.invalidCount == 0 ? const Color(0xFFE8F5E9) : const Color(0xFFFFF8E1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('ચકાસણી રિપોર્ટ (Validation)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        if (val.errors.isNotEmpty)
                          TextButton.icon(
                            icon: const Icon(Icons.download, size: 16, color: Colors.red),
                            label: const Text('Error Report (.csv)', style: TextStyle(color: Colors.red, fontSize: 12)),
                            onPressed: () => _downloadErrorReport(val.generateErrorReportCsv(), 'csv_validation_errors.csv'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _statChip('કુલ પંક્તિ', '${val.totalRows}', Colors.black87),
                        _statChip('માન્ય', '${val.validCount}', const Color(0xFF2E7D32)),
                        _statChip('અમાન્ય', '${val.invalidCount}', Colors.red),
                        _statChip('ડુપ્લિકેટ', '${val.duplicateInFileCount}', Colors.orange[800]!),
                      ],
                    ),
                    if (val.errors.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text('પંક્તિ મુજબની ક્ષતિઓ (Row-wise Errors):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red)),
                      const SizedBox(height: 4),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 150),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: val.errors.length,
                          itemBuilder: (_, idx) {
                            final err = val.errors[idx];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text('• ${err.toString()}', style: const TextStyle(fontSize: 11, color: Colors.red)),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // 4. Preview All Valid Questions
            if (val.validQuestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'પ્રશ્નોનો પ્રિવ્યુ (${val.validQuestions.length} માન્ય MCQs)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0D253F)),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: val.validQuestions.length,
                          separatorBuilder: (_, __) => const Divider(height: 12),
                          itemBuilder: (_, idx) {
                            final q = val.validQuestions[idx];
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Row ${q.rowNumber} | ${q.examId.toUpperCase()} | ${q.topicId} | Test: ${q.testId.isEmpty ? "-" : q.testId}',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blueGrey[700]),
                                ),
                                const SizedBox(height: 2),
                                Text(q.question, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 2,
                                  children: List.generate(4, (oi) {
                                    final isAns = oi == q.correctAnswerIndex;
                                    final label = ['A', 'B', 'C', 'D'][oi];
                                    return Text(
                                      '$label) ${q.options[oi]}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: isAns ? FontWeight.bold : FontWeight.normal,
                                        color: isAns ? const Color(0xFF2E7D32) : Colors.black87,
                                      ),
                                    );
                                  }),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_isImporting) ...[
                        LinearProgressIndicator(
                          value: _progressTotal > 0 ? (_progressCurrent / _progressTotal) : null,
                          color: const Color(0xFF0D253F),
                        ),
                        const SizedBox(height: 6),
                        Text('$_progressStatus ($_progressCurrent / $_progressTotal)',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32))),
                      ] else
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2E7D32),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 46),
                          ),
                          icon: const Icon(Icons.cloud_upload),
                          label: Text('Confirm & Import ${val.validQuestions.length} Valid MCQs'),
                          onPressed: () => _confirmAndRunImport(val.validQuestions),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],

          // 5. Final Import Summary & Retry
          if (_importResult != null) ...[
            const SizedBox(height: 10),
            Card(
              color: _importResult!.failedCount == 0 ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ઇમ્પોર્ટ પરિણામ (Import Summary)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _statChip('સફળ (New)', '${_importResult!.successCount}', const Color(0xFF2E7D32)),
                        _statChip('ડુપ્લિકેટ', '${_importResult!.duplicateCount}', Colors.orange[800]!),
                        _statChip('ટેસ્ટ મેપ્ડ', '${_importResult!.mappedCount}', const Color(0xFF1565C0)),
                        _statChip('નિષ્ફળ', '${_importResult!.failedCount}', Colors.red),
                      ],
                    ),
                    if (_importResult!.importErrors.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('ઇમ્પોર્ટ ચેતવણી/ક્ષતિઓ:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red)),
                          TextButton.icon(
                            icon: const Icon(Icons.download, size: 16, color: Colors.red),
                            label: const Text('Error Report (.csv)', style: TextStyle(color: Colors.red, fontSize: 12)),
                            onPressed: () => _downloadErrorReport(_importResult!.generateErrorReportCsv(), 'import_failed_report.csv'),
                          ),
                        ],
                      ),
                      ..._importResult!.importErrors.take(15).map((e) => Text('• $e', style: const TextStyle(fontSize: 11, color: Colors.red))),
                    ],
                    if (_importResult!.failedQuestions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800], foregroundColor: Colors.white),
                        icon: const Icon(Icons.refresh),
                        label: Text('નિષ્ફળ ${_importResult!.failedQuestions.length} પ્રશ્નો ફરી પ્રયાસ કરો (Retry)'),
                        onPressed: _isImporting ? null : () => _confirmAndRunImport(_importResult!.failedQuestions),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statChip(String label, String val, Color color) {
    return Column(
      children: [
        Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: TextStyle(fontSize: 10.5, color: Colors.grey[700])),
      ],
    );
  }
}
