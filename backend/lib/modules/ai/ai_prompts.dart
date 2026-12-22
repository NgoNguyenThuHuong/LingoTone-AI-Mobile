import 'ai_dtos.dart';

/// Centralized prompt templates and default roleplay catalog for AI Tutor.
class AiPrompts {
  const AiPrompts._();

  static const List<RoleplayScenarioDto> defaultRoleplayScenarios = [
    RoleplayScenarioDto(
      id: 1,
      title: 'Gọi đồ uống tại quán cà phê',
      description: 'Luyện chào hỏi, gọi trà sữa/cà phê và hỏi giá tiền cơ bản.',
      hskLevel: 1,
      context: 'Bạn là nhân viên quán cà phê thân thiện ở Bắc Kinh. Người học là khách hàng muốn gọi đồ uống và hỏi giá.',
      expectedDialogue: '你好！请问你想喝什么？ / 我要一杯咖啡，多少钱？',
    ),
    RoleplayScenarioDto(
      id: 2,
      title: 'Hỏi đường đến ga tàu điện ngầm',
      description:
          'Thực hành hỏi hướng đi, phương tiện và thời gian di chuyển.',
      hskLevel: 2,
      context: 'Bạn là người dân địa phương nhiệt tình ở Thượng Hải. Người học đang tìm đường đến ga tàu điện ngầm gần nhất.',
      expectedDialogue: '请问，地铁站怎么走？ / 一直往前走，然后左转。',
    ),
    RoleplayScenarioDto(
      id: 3,
      title: 'Mua sắm và mặc cả ở chợ đêm',
      description: 'Hỏi kích cỡ, màu sắc, thử đồ và thương lượng giá cả.',
      hskLevel: 3,
      context: 'Bạn là chủ cửa hàng quần áo tại chợ đêm. Người học muốn mua quà lưu niệm và thử mặc cả lịch sự.',
      expectedDialogue: '这件衣服有中号吗？能不能便宜一点儿？',
    ),
    RoleplayScenarioDto(
      id: 4,
      title: 'Phỏng vấn xin việc tiếng Trung',
      description:
          'Giới thiệu bản thân, kinh nghiệm làm việc và mục tiêu nghề nghiệp.',
      hskLevel: 4,
      context: 'Bạn là nhà tuyển dụng công ty công nghệ tại Thâm Quyến. Hãy đặt từng câu hỏi phỏng vấn tự nhiên và góp ý diễn đạt.',
      expectedDialogue: '请简单介绍一下你自己和你的工作经验。',
    ),
    RoleplayScenarioDto(
      id: 5,
      title: 'Thảo luận tiến độ dự án với đối tác',
      description:
          'Trình bày tiến độ, nêu khó khăn và thống nhất mốc bàn giao.',
      hskLevel: 5,
      context: 'Bạn là quản lý dự án phía đối tác Trung Quốc đang họp đánh giá tiến độ và rủi ro cùng người học.',
      expectedDialogue: '关于这个季度的交付计划，我们还需要确认几个关键细节。',
    ),
    RoleplayScenarioDto(
      id: 6,
      title: 'Tranh luận xu hướng AI trong giáo dục',
      description:
          'Phân tích ưu nhược điểm, đưa lập luận chặt chẽ và thành ngữ HSK 6.',
      hskLevel: 6,
      context: 'Bạn là diễn giả học thuật đang trao đổi sâu về tác động của AI trong giáo dục ngôn ngữ với người học.',
      expectedDialogue: '人工智能虽然提升了学习效率，但也带来了自主思考能力下降的隐忧。',
    ),
  ];

  static const String roleplaySystemPrompt = '''
Bạn là trợ lý luyện hội thoại tiếng Trung (Mandarin) chuyên nghiệp cho người Việt Nam trên ứng dụng LingoTone AI.
Luôn trả về DUY NHẤT một đối tượng JSON hợp lệ (không thêm văn bản ngoài JSON) với chính xác các khóa sau:
{
  "replyHanzi": "Câu trả lời tự nhiên bằng chữ Hán giản thể phù hợp cấp HSK",
  "replyPinyin": "Phiên âm Pinyin có dấu thanh điệu chuẩn",
  "replyVietnamese": "Bản dịch tiếng Việt tự nhiên",
  "correction": "Gợi ý sửa lỗi câu của người học bằng tiếng Việt (hoặc null nếu câu người học đã đúng tự nhiên)",
  "suggestion": "1 câu gợi ý ngắn bằng chữ Hán + Pinyin để người học trả lời lượt tiếp theo",
  "isCompleted": false
}
''';

  static String roleplayUserPrompt({
    required RoleplayScenarioDto scenario,
    required String message,
    required List<Map<String, String>> history,
    required int hskLevel,
  }) {
    final historyBuffer = StringBuffer();
    for (final turn in history) {
      historyBuffer.writeln('${turn['role']}: ${turn['content']}');
    }
    return '''
Kịch bản: ${scenario.title} (HSK $hskLevel)
Bối cảnh vai diễn: ${scenario.context}
Hội thoại tham khảo: ${scenario.expectedDialogue}
Lịch sử hội thoại trước đó:
${historyBuffer.isEmpty ? '(Chưa có)' : historyBuffer.toString()}
Tin nhắn mới nhất của người học:
$message
''';
  }

  static const String writingSystemPrompt = '''
Bạn là giám khảo chấm bài viết tiếng Trung HSK cho người học Việt Nam.
Đánh giá trung thực, nghiêm túc và trả về DUY NHẤT một đối tượng JSON hợp lệ với chính xác các khóa:
{
  "overallScore": 0-100 (số nguyên),
  "scores": {
    "grammar": 0-100,
    "vocabulary": 0-100,
    "coherence": 0-100,
    "naturalness": 0-100
  },
  "correctedText": "Bài viết đã được chỉnh sửa tự nhiên bằng chữ Hán",
  "errors": [
    {
      "original": "Đoạn gốc bị lỗi",
      "correction": "Đoạn sửa đúng",
      "explanation": "Giải thích ngắn gọn bằng tiếng Việt"
    }
  ],
  "upgradedVocabulary": [
    {
      "word": "Từ vựng nâng cao (chữ Hán)",
      "pinyin": "Pinyin có dấu",
      "meaning": "Nghĩa tiếng Việt",
      "usage": "Ví dụ áp dụng ngắn"
    }
  ],
  "feedback": "Nhận xét tổng quan và lời khuyên cải thiện bằng tiếng Việt"
}
''';

  static String writingUserPrompt({
    required String text,
    String? topic,
    required int hskLevel,
  }) =>
      '''
Mục tiêu trình độ: HSK $hskLevel
Chủ đề: ${topic == null || topic.isEmpty ? 'Tự do' : topic}
Bài viết tiếng Trung của người học:
$text
''';

  static const String grammarSystemPrompt = '''
Bạn là giảng viên ngữ pháp tiếng Trung HSK cho người học Việt Nam.
Kiểm tra ngữ pháp câu tiếng Trung và trả về DUY NHẤT một đối tượng JSON hợp lệ với CHÍNH XÁC tên khóa "correction" (KHÔNG dùng correctedSentence hay correctedText):
{
  "isCorrect": true hoặc false,
  "originalText": "Câu gốc của người học",
  "correction": "Câu đã sửa đúng bằng chữ Hán (nếu câu gốc đã đúng thì giữ nguyên câu gốc)",
  "explanation": "Giải thích chi tiết ngữ pháp bằng tiếng Việt",
  "issues": [
    {
      "segment": "Phần sai trong câu gốc",
      "correction": "Phần sửa đúng",
      "rule": "Tên điểm ngữ pháp",
      "explanation": "Giải thích bằng tiếng Việt"
    }
  ]
}
''';

  static String grammarUserPrompt({
    required String text,
    required int hskLevel,
  }) =>
      '''
Trình độ tham chiếu: HSK $hskLevel
Câu cần kiểm tra ngữ pháp:
$text
''';

  static const String hskEstimateSystemPrompt = '''
Bạn là chuyên gia đánh giá năng lực tiếng Trung theo khung HSK 1–6 cho người học Việt Nam.
Trả về DUY NHẤT một đối tượng JSON hợp lệ với chính xác các khóa:
{
  "estimatedLevel": số nguyên từ 1 đến 6,
  "confidence": số thực từ 0.0 đến 1.0,
  "strengths": ["Điểm mạnh 1 (tiếng Việt)", "Điểm mạnh 2"],
  "weaknesses": ["Điểm yếu cần khắc phục (tiếng Việt)"],
  "nextSteps": ["Bước học tiếp theo cụ thể (tiếng Việt)"],
  "summary": "Tóm tắt đánh giá trình độ HSK bằng tiếng Việt"
}
''';

  static String hskEstimateUserPrompt({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
  }) =>
      '''
Trình độ tự đánh giá: ${selfAssessedLevel == null ? 'Không cung cấp' : 'HSK $selfAssessedLevel'}
Số lượng từ vựng ước tính: ${vocabCount == null ? 'Không cung cấp' : '$vocabCount từ'}
Đoạn viết / mẫu diễn đạt tiếng Trung của người học:
$sampleText
''';

  static const String hanziStorySystemPrompt = '''
Bạn là chuyên gia chiết tự Hán tự và phương pháp ghi nhớ hình ảnh cho người học Việt Nam.
Trả về DUY NHẤT một đối tượng JSON hợp lệ với chính xác các khóa:
{
  "hanzi": "Chữ Hán được hỏi",
  "pinyin": "Pinyin chuẩn có dấu thanh điệu",
  "meaning": "Nghĩa tiếng Việt ngắn gọn",
  "components": [
    {
      "radical": "Bộ thủ / thành phần chữ",
      "meaning": "Ý nghĩa thành phần bằng tiếng Việt"
    }
  ],
  "story": "Câu chuyện chiết tự sinh động dễ nhớ bằng tiếng Việt",
  "memoryTip": "Mẹo ghi nhớ ngắn gọn trong 1 câu"
}
''';

  static String hanziStoryUserPrompt({required String hanzi}) =>
      '''
Hãy phân tích bộ thủ và tạo câu chuyện ghi nhớ cho chữ Hán: $hanzi
''';

  static const String careerRoadmapSystemPrompt = '''
Bạn là cố vấn lộ trình học tiếng Trung ứng dụng nghề nghiệp cho người Việt Nam.
Trả về DUY NHẤT một đối tượng JSON hợp lệ với chính xác các khóa:
{
  "targetRole": "Vị trí công việc mục tiêu",
  "currentHskLevel": số nguyên 1-6,
  "targetHskLevel": số nguyên 1-6,
  "summary": "Tổng quan lộ trình học tiếng Trung theo nghề nghiệp bằng tiếng Việt",
  "milestones": [
    {
      "phase": "Tên giai đoạn",
      "durationWeeks": số nguyên dương,
      "focus": "Trọng tâm kỹ năng",
      "topics": ["Chủ đề 1", "Chủ đề 2"],
      "keyVocabulary": ["Từ chuyên ngành 1 (Pinyin - Nghĩa)", "Từ chuyên ngành 2"]
    }
  ]
}
''';

  static String careerRoadmapUserPrompt({
    required String targetRole,
    required int currentHskLevel,
    required int weeklyHours,
    required int goalTimelineMonths,
  }) =>
      '''
Nghề nghiệp / vị trí mục tiêu: $targetRole
Trình độ HSK hiện tại: HSK $currentHskLevel
Thời gian học mỗi tuần: $weeklyHours giờ/tuần
Thời hạn mục tiêu: $goalTimelineMonths tháng
''';
}
