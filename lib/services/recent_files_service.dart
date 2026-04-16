import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the last [_maxCount] opened JSON files across sessions.
class RecentFilesService {
  static const _key = 'recent_files';
  static const _maxCount = 10;

  static final RecentFilesService _instance = RecentFilesService._();
  RecentFilesService._();
  factory RecentFilesService() => _instance;

  Future<void> add(File file) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_key) ?? [];
    paths.remove(file.path);
    paths.insert(0, file.path);
    if (paths.length > _maxCount) paths.length = _maxCount;
    await prefs.setStringList(_key, paths);
  }

  Future<List<File>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key) ?? [])
        .map(File.new)
        .where((f) => f.existsSync())
        .toList();
  }

  Future<void> remove(File file) async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_key) ?? [];
    paths.remove(file.path);
    await prefs.setStringList(_key, paths);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
