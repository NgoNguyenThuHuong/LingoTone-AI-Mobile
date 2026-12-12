/// Backend API endpoint paths mapped from LingoToneMVC.
///
/// Note: Endpoints requiring mobile JWT support will be exposed under `/api/...`
/// during backend integration phases.
class ApiEndpoints {
  const ApiEndpoints._();

  // AI endpoints (existing JSON endpoints in AiController)
  static const String analyzeHanzi = '/Ai/AnalyzeHanzi';
  static const String generateCareerRoadmap = '/Ai/GenerateCareerRoadmap';
  static const String correctGrammar = '/Ai/CorrectGrammar';
  static const String generateQuiz = '/Ai/GenerateQuiz';
  static const String translateEngToVie = '/Ai/TranslateEngToVie';
  static const String evaluateWriting = '/Ai/EvaluateWriting';
  static const String estimateHskLevel = '/Ai/EstimateHskLevel';
  static const String chatRoleplay = '/Ai/ChatRoleplay';
  static const String generateHanziStory = '/Ai/GenerateHanziStory';

  // Character & Grammar JSON endpoints
  static const String characterDetail = '/Character/Detail';
  static const String checkGrammar = '/Grammar/CheckGrammar';
}
