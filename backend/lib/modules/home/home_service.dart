import 'home_repository.dart';

class HomeService {
  HomeService(this._repo);

  final HomeRepository _repo;

  Future<Map<String, dynamic>> getDashboard(String userId) =>
      _repo.getDashboard(userId);
}
