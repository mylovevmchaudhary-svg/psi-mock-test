import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Represents a single row-level validation or import error.
class BulkCsvRowError {
  final int rowNumber;
  final String field;
  final String message;
  final String questionPreview;

  const BulkCsvRowError({
    required this.rowNumber,
    required this.field,
    required this.message,
    this.questionPreview = '',
  });

  @override
  String toString() => 'Row $rowNumber [$field]: $message';
}

/// Represents a validated MCQ parsed from the 13-column CSV format.
class BulkParsedQuestion {
  final int rowNumber;
  final String examId;
  final String testId;
  final String subject;
  final String topic;
  final String topicId;
  final String question;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;
  final int correctAnswerIndex; // 0=A, 1=B, 2=C, 3=D
  final String explanation;
  final String difficulty;
  final String questionHash;

  const BulkParsedQuestion({
    required this.rowNumber,
    required this.examId,
    required this.testId,
    required this.subject,
    required this.topic,
    required this.topicId,
    required this.question,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
    required this.correctAnswerIndex,
    required this.explanation,
    required this.difficulty,
    required this.questionHash,
  });

  List<String> get options => [optionA, optionB, optionC, optionD];

  String get correctLetter {
    const letters = ['A', 'B', 'C', 'D'];
    if (correctAnswerIndex >= 0 && correctAnswerIndex < 4) {
      return letters[correctAnswerIndex];
    }
    return 'A';
  }
}

/// Result of pre-import CSV validation.
class BulkCsvValidationResult {
  final int totalRows;
  final int validCount;
  final int invalidCount;
  final int duplicateInFileCount;
  final List<BulkParsedQuestion> validQuestions;
  final List<BulkCsvRowError> errors;

  const BulkCsvValidationResult({
    required this.totalRows,
    required this.validCount,
    required this.invalidCount,
    required this.duplicateInFileCount,
    required this.validQuestions,
    required this.errors,
  });

  bool get hasValidQuestions => validQuestions.isNotEmpty;

  /// Generates a UTF-8 CSV error report for download.
  String generateErrorReportCsv() {
    final sb = StringBuffer();
    sb.writeln('row_number,field,error_message,question_preview');
    for (final e in errors) {
      String esc(String s) => '"${s.replaceAll('"', '""')}"';
      sb.writeln('${e.rowNumber},${esc(e.field)},${esc(e.message)},${esc(e.questionPreview)}');
    }
    return sb.toString();
  }
}

/// Result of executing a Bulk MCQ Import into Firestore.
class BulkImportResult {
  final int totalAttempted;
  final int successCount;
  final int duplicateCount;
  final int failedCount;
  final int mappedCount;
  final List<BulkParsedQuestion> failedQuestions;
  final List<BulkCsvRowError> importErrors;

  const BulkImportResult({
    required this.totalAttempted,
    required this.successCount,
    required this.duplicateCount,
    required this.failedCount,
    required this.mappedCount,
    required this.failedQuestions,
    required this.importErrors,
  });

  String generateErrorReportCsv() {
    final sb = StringBuffer();
    sb.writeln('row_number,field,error_message,question_preview');
    for (final e in importErrors) {
      String esc(String s) => '"${s.replaceAll('"', '""')}"';
      sb.writeln('${e.rowNumber},${esc(e.field)},${esc(e.message)},${esc(e.questionPreview)}');
    }
    return sb.toString();
  }
}

/// Core 13-Column CSV Bulk MCQ Parser, Validator & Deduplicator.
class BulkMcqCsvEngine {
  static const List<String> requiredColumns = [
    'exam_id',
    'test_id',
    'subject',
    'topic',
    'topic_id',
    'question',
    'option_a',
    'option_b',
    'option_c',
    'option_d',
    'correct_answer',
    'explanation',
    'difficulty',
  ];

  /// Stable SHA-256 hash based on normalized: exam_id, topic_id, question text.
  static String computeHash(String examId, String topicId, String questionText) {
    String norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final normExam = normalizeExamId(examId);
    final combined = '$normExam|${norm(topicId)}|${norm(questionText)}';
    return sha256.convert(utf8.encode(combined)).toString();
  }

  /// Normalizes exam_id while keeping PSI and Constable strictly separated.
  static String normalizeExamId(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'psi' || v == 'gujarat_psi' || v.contains('psi')) return 'psi';
    if (v == 'constable' || v == 'lrd' || v == 'gujarat_lrd' || v.contains('constable') || v.contains('lrd')) {
      return 'constable';
    }
    return v;
  }

  /// Checks whether raw exam_id is a recognized PSI or Constable exam.
  static bool isValidExamId(String raw) {
    final v = raw.trim().toLowerCase();
    return v == 'constable' || v == 'gujarat_lrd' || v == 'lrd' || v == 'psi' || v == 'gujarat_psi';
  }

  /// Sample 13-Column CSV template matching the exact specification.
  static String generateSampleTemplate({String examId = 'constable'}) {
    final isPsi = examId.toLowerCase().contains('psi');
    if (isPsi) {
      return '''exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
psi,psi_test_01,Constitution of India and Public Administration,ભારતીય બંધારણ — આમુખ અને મૂળભૂત અધિકારો,psi_const_t1,"ભારતીય બંધારણના કયા અનુચ્છેદમાં સમાનતાનો અધિકાર આપવામાં આવ્યો છે?","અનુચ્છેદ 14 થી 18","અનુચ્છેદ 19 થી 22","અનુચ્છેદ 23 થી 24","અનુચ્છેદ 25 થી 28",0,"અનુચ્છેદ 14 થી 18 સમાનતાના અધિકાર સાથે સંબંધિત છે.",easy
psi,psi_test_01,Reasoning and Data Interpretation,તાર્કિક કસોટીઓ અને ડેટા અર્થઘટન,psi_reas_t1,"શ્રેણી પૂર્ણ કરો: 2, 6, 12, 20, 30, ?","40","42","44","46",1,"તફાવત +4, +6, +8, +10, +12 હોવાથી સાચો જવાબ 42 છે.",medium''';
    }
    return '''exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
constable,constable_test_01,સામાન્ય જ્ઞાન,ભારતીય બંધારણ,constitution_01,"ભારતનું બંધારણ ક્યારે અમલમાં આવ્યું?","15 ઓગસ્ટ 1947","26 જાન્યુઆરી 1950","2 ઓક્ટોબર 1950","26 નવેમ્બર 1949",1,"ભારતનું બંધારણ 26 જાન્યુઆરી 1950ના રોજ અમલમાં આવ્યું.",easy
constable,constable_test_01,Reasoning and Data Interpretation,તાર્કિક કસોટીઓ,lrd_reas_t1,"જો CAT = 24 અને DOG = 26 હોય, તો RAT = ?","39","40","42","44",0,"R(18) + A(1) + T(20) = 39.",medium''';
  }

  /// RFC 4180 compliant CSV parser with UTF-8 BOM stripping.
  static List<List<String>> parseCsv(String rawInput) {
    String input = rawInput;
    if (input.startsWith('\uFEFF')) {
      input = input.substring(1);
    }
    final List<List<String>> rows = [];
    List<String> currentRow = [];
    final StringBuffer currentField = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < input.length; i++) {
      final char = input[i];
      if (inQuotes) {
        if (char == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(char);
        }
      } else {
        if (char == '"') {
          inQuotes = true;
        } else if (char == ',') {
          currentRow.add(currentField.toString().trim());
          currentField.clear();
        } else if (char == '\r') {
          if (i + 1 < input.length && input[i + 1] == '\n') i++;
          currentRow.add(currentField.toString().trim());
          currentField.clear();
          if (currentRow.any((f) => f.isNotEmpty)) rows.add(currentRow);
          currentRow = [];
        } else if (char == '\n') {
          currentRow.add(currentField.toString().trim());
          currentField.clear();
          if (currentRow.any((f) => f.isNotEmpty)) rows.add(currentRow);
          currentRow = [];
        } else {
          currentField.write(char);
        }
      }
    }

    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString().trim());
      if (currentRow.any((f) => f.isNotEmpty)) rows.add(currentRow);
    }
    return rows;
  }

  /// Parses and validates all rows of a 13-column CSV file.
  static BulkCsvValidationResult validateCsv(String rawCsv) {
    final rows = parseCsv(rawCsv);
    if (rows.isEmpty) {
      return const BulkCsvValidationResult(
        totalRows: 0,
        validCount: 0,
        invalidCount: 1,
        duplicateInFileCount: 0,
        validQuestions: [],
        errors: [
          BulkCsvRowError(
            rowNumber: 0,
            field: 'file',
            message: 'CSV ફાઈલ ખાલી છે અથવા કોઈ ડેટા મળ્યો નથી.',
          ),
        ],
      );
    }

    // Header mapping
    final headerRow = rows.first.map((h) => h.trim().toLowerCase()).toList();
    final Map<String, int> colIdx = {};
    bool hasHeader = headerRow.contains('question') || headerRow.contains('exam_id') || headerRow.contains('option_a');

    if (hasHeader) {
      for (int i = 0; i < headerRow.length; i++) {
        colIdx[headerRow[i]] = i;
      }
    } else {
      for (int i = 0; i < requiredColumns.length; i++) {
        colIdx[requiredColumns[i]] = i;
      }
    }

    final List<BulkCsvRowError> errors = [];
    final List<BulkParsedQuestion> validQuestions = [];
    final Set<String> seenHashes = {};
    int invalidRowCount = 0;
    int duplicateInFileCount = 0;

    if (hasHeader) {
      for (final req in ['exam_id', 'subject', 'topic', 'topic_id', 'question', 'option_a', 'option_b', 'option_c', 'option_d', 'correct_answer']) {
        if (!colIdx.containsKey(req)) {
          errors.add(BulkCsvRowError(
            rowNumber: 1,
            field: req,
            message: 'જરૂરી કૉલમ "$req" હેડરમાં નથી.',
          ));
        }
      }
      if (errors.isNotEmpty) {
        return BulkCsvValidationResult(
          totalRows: rows.length - 1,
          validCount: 0,
          invalidCount: rows.length - 1,
          duplicateInFileCount: 0,
          validQuestions: const [],
          errors: errors,
        );
      }
    }

    final startRow = hasHeader ? 1 : 0;
    final int totalDataRows = rows.length - startRow;

    for (int r = startRow; r < rows.length; r++) {
      final row = rows[r];
      final rowNum = r + 1;

      String col(String name, int fallbackIdx) {
        final idx = colIdx[name] ?? fallbackIdx;
        if (idx >= 0 && idx < row.length) return row[idx].trim();
        return '';
      }

      final rawExamId = col('exam_id', 0);
      final testId = col('test_id', 1);
      final subject = col('subject', 2);
      final topic = col('topic', 3);
      final topicId = col('topic_id', 4);
      final question = col('question', 5);
      final optA = col('option_a', 6);
      final optB = col('option_b', 7);
      final optC = col('option_c', 8);
      final optD = col('option_d', 9);
      final correctRaw = col('correct_answer', 10);
      final explanation = col('explanation', 11);
      final difficultyRaw = col('difficulty', 12);

      final preview = question.length > 60 ? '${question.substring(0, 60)}...' : question;
      bool rowHasError = false;

      void addErr(String field, String msg) {
        rowHasError = true;
        errors.add(BulkCsvRowError(
          rowNumber: rowNum,
          field: field,
          message: msg,
          questionPreview: preview,
        ));
      }

      if (rawExamId.isEmpty || !isValidExamId(rawExamId)) {
        addErr('exam_id', 'અમાન્ય exam_id "$rawExamId" (constable અથવા psi હોવું જોઈએ).');
      }
      if (subject.isEmpty) {
        addErr('subject', 'subject ખાલી છે.');
      }
      if (topic.isEmpty) {
        addErr('topic', 'topic ખાલી છે.');
      }
      if (topicId.isEmpty) {
        addErr('topic_id', 'topic_id ખાલી છે.');
      }
      if (question.isEmpty) {
        addErr('question', 'question ટેક્સ્ટ ખાલી છે.');
      }
      if (optA.isEmpty) addErr('option_a', 'option_a ખાલી છે.');
      if (optB.isEmpty) addErr('option_b', 'option_b ખાલી છે.');
      if (optC.isEmpty) addErr('option_c', 'option_c ખાલી છે.');
      if (optD.isEmpty) addErr('option_d', 'option_d ખાલી છે.');

      final parsedCorrect = int.tryParse(correctRaw);
      if (parsedCorrect == null || parsedCorrect < 0 || parsedCorrect > 3) {
        addErr('correct_answer', 'અમાન્ય correct_answer "$correctRaw" (ફક્ત 0, 1, 2, અથવા 3 માન્ય છે).');
      }

      final normExam = rawExamId.trim().toLowerCase();
      final qHash = computeHash(normExam, topicId, question);
      if (!rowHasError && seenHashes.contains(qHash)) {
        duplicateInFileCount++;
        addErr('duplicate', 'આ પ્રશ્ન CSV ફાઈલમાં ડુપ્લિકેટ છે (સમાન exam_id, topic_id, question).');
      }

      if (rowHasError) {
        invalidRowCount++;
        continue;
      }

      seenHashes.add(qHash);

      final diffLower = difficultyRaw.toLowerCase();
      final difficulty = (diffLower == 'easy' || diffLower == 'medium' || diffLower == 'hard')
          ? diffLower
          : 'medium';

      validQuestions.add(BulkParsedQuestion(
        rowNumber: rowNum,
        examId: normExam,
        testId: testId,
        subject: subject,
        topic: topic,
        topicId: topicId,
        question: question,
        optionA: optA,
        optionB: optB,
        optionC: optC,
        optionD: optD,
        correctAnswerIndex: parsedCorrect!,
        explanation: explanation,
        difficulty: difficulty,
        questionHash: qHash,
      ));
    }

    return BulkCsvValidationResult(
      totalRows: totalDataRows,
      validCount: validQuestions.length,
      invalidCount: invalidRowCount,
      duplicateInFileCount: duplicateInFileCount,
      validQuestions: validQuestions,
      errors: errors,
    );
  }
}
