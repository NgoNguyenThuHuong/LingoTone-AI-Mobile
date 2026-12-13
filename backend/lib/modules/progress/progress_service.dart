import 'progress_repository.dart';

class ProgressService {
  ProgressService(this._repo);

  final ProgressRepository _repo;

  Future<Map<String, dynamic>> getProgress(String userId) =>
      _repo.getProgress(userId);
}
