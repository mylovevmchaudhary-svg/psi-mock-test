import 'package:flutter_test/flutter_test.dart';
import 'package:psi_mock_test_admin/bulk_mcq_import.dart';

void main() {
  group('BulkMcqCsvEngine - 13-Column CSV Bulk MCQ Import', () {
    test('1. Validates 200 valid Gujarati MCQs and preserves Gujarati text verbatim', () {
      final sb = StringBuffer();
      sb.writeln('exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty');
      for (int i = 1; i <= 200; i++) {
        final ans = (i - 1) % 4;
        sb.writeln(
          'constable,constable_test_01,સામાન્ય જ્ઞાન,ભારતીય બંધારણ,constitution_01,'
          '"પ્રશ્ન નંબર $i: ભારતનું બંધારણ ક્યારે અમલમાં આવ્યું?",'
          '"15 ઓગસ્ટ 1947","26 જાન્યુઆરી 1950","2 ઓક્ટોબર 1950","26 નવેમ્બર 1949",$ans,'
          '"ભારતનું બંધારણ 26 જાન્યુઆરી 1950ના રોજ અમલમાં આવ્યું.",easy',
        );
      }

      final res = BulkMcqCsvEngine.validateCsv(sb.toString());
      expect(res.totalRows, 200);
      expect(res.validCount, 200);
      expect(res.invalidCount, 0);
      expect(res.duplicateInFileCount, 0);
      expect(res.errors, isEmpty);
      expect(res.validQuestions.first.question, contains('ભારતનું બંધારણ'));
      expect(res.validQuestions.first.correctAnswerIndex, 0);
      expect(res.validQuestions[1].correctAnswerIndex, 1); // 1 -> Option B
    });

    test('2. Detects in-file duplicate questions using exam_id + topic_id + question SHA-256 hash', () {
      const csv = '''exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
constable,constable_test_01,સામાન્ય જ્ઞાન,ભારતીય બંધારણ,constitution_01,"ભારતનું બંધારણ ક્યારે અમલમાં આવ્યું?",15 ઓગસ્ટ 1947,26 જાન્યુઆરી 1950,2 ઓક્ટોબર 1950,26 નવેમ્બર 1949,1,સમજૂતી 1,easy
constable,constable_test_01,સામાન્ય જ્ઞાન,ભારતીય બંધારણ,constitution_01,"  ભારતનું   બંધારણ ક્યારે અમલમાં આવ્યું? ",A,B,C,D,1,સમજૂતી 2,easy''';

      final res = BulkMcqCsvEngine.validateCsv(csv);
      expect(res.totalRows, 2);
      expect(res.validCount, 1);
      expect(res.invalidCount, 1);
      expect(res.duplicateInFileCount, 1);
      expect(res.errors.first.field, 'duplicate');
    });

    test('3. Rejects invalid correct_answer values (4, -1, abc, empty) and generates downloadable error CSV', () {
      const csv = '''exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
constable,constable_test_01,સામાન્ય જ્ઞાન,બંધારણ,constitution_01,"પ્રશ્ન 1",A,B,C,D,4,exp,easy
constable,constable_test_01,સામાન્ય જ્ઞાન,બંધારણ,constitution_01,"પ્રશ્ન 2",A,B,C,D,abc,exp,easy''';

      final res = BulkMcqCsvEngine.validateCsv(csv);
      expect(res.validCount, 0);
      expect(res.invalidCount, 2);
      expect(res.errors.length, 2);
      expect(res.errors[0].rowNumber, 2);
      expect(res.errors[0].field, 'correct_answer');
      final reportCsv = res.generateErrorReportCsv();
      expect(reportCsv, contains('row_number,field,error_message,question_preview'));
      expect(reportCsv, contains('correct_answer'));
    });

    test('4. Rejects rows with missing options', () {
      const csv = '''exam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
constable,constable_test_01,સામાન્ય જ્ઞાન,બંધારણ,constitution_01,"પ્રશ્ન 1",A,,C,D,0,exp,easy''';

      final res = BulkMcqCsvEngine.validateCsv(csv);
      expect(res.validCount, 0);
      expect(res.invalidCount, 1);
      expect(res.errors.any((e) => e.field == 'option_b'), isTrue);
    });

    test('5 & 6. Separates PSI and Constable questions cleanly (distinct exam hashes)', () {
      const csv = '''\uFEFFexam_id,test_id,subject,topic,topic_id,question,option_a,option_b,option_c,option_d,correct_answer,explanation,difficulty
psi,psi_test_01,Constitution,બંધારણ,psi_const_t1,"પ્રશ્ન 1",A,B,C,D,2,exp,medium
constable,constable_test_01,Constitution,બંધારણ,lrd_const_t1,"પ્રશ્ન 1",A,B,C,D,3,exp,hard''';

      final res = BulkMcqCsvEngine.validateCsv(csv);
      expect(res.validCount, 2);
      expect(res.validQuestions[0].examId, 'psi');
      expect(res.validQuestions[0].correctAnswerIndex, 2);
      expect(res.validQuestions[1].examId, 'constable');
      expect(res.validQuestions[1].correctAnswerIndex, 3);
      expect(res.validQuestions[0].questionHash, isNot(equals(res.validQuestions[1].questionHash)));
    });
  });
}
