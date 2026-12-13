import 'package:shelf/shelf.dart';

import '../../config/server_config.dart';
import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'gamification_service.dart';

class GamificationHandler {
  GamificationHandler(this._service, this._config);

  final GamificationService _service;
  final ServerConfig _config;

  Future<Response> getProfile(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final profile = await _service.getProfile(userId);
    return JsonResponse.ok(profile.toJson());
  }

  Future<Response> updateProfile(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final updated = await _service.updateProfile(userId, body);
    return JsonResponse.ok(updated.toJson(), message: 'Profile updated.');
  }

  Future<Response> getMissions(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final missions = await _service.getMissions(userId);
    return JsonResponse.ok(missions.map((m) => m.toJson()).toList());
  }

  Future<Response> claimMission(Request request, String missionKey) async {
    final userId = request.context[authContextUserIdKey] as String;
    final result = await _service.claimMission(userId, missionKey);
    return JsonResponse.ok(result, message: 'Mission claimed.');
  }

  Future<Response> getAchievements(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final list = await _service.getAchievements(userId);
    return JsonResponse.ok(list.map((a) => a.toJson()).toList());
  }

  Future<Response> getLeaderboard(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final period = request.url.queryParameters['period'];
    final entries = await _service.getLeaderboard(userId, period: period);
    return JsonResponse.ok(entries.map((e) => e.toJson()).toList());
  }
}
