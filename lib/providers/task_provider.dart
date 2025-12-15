import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/task_api.dart';
import '../local/task_local_db.dart';
import '../models/task.dart';

class TaskProvider extends ChangeNotifier {
  final TaskApiService _apiService;
  final TaskLocalDb _localDb;

  TaskProvider(this._apiService, this._localDb);

  static const String _pendingDeletionsKey = 'pending_deletions';

  // Auth state
  bool _isAuthenticated = false;
  bool _isAuthLoading = true;
  bool _isTaskLoading = false;
  String? _email;
  String? _userId;
  String? _errorMessage;

  // Task state
  List<Task> _tasks = [];
  bool _isSyncing = false;

  // Getters
  bool get isAuthenticated => _isAuthenticated;
  bool get isAuthLoading => _isAuthLoading;
  bool get isTaskLoading => _isTaskLoading;
  bool get isSyncing => _isSyncing;
  String? get email => _email;
  String? get userId => _userId;
  String? get errorMessage => _errorMessage;
  List<Task> get tasks => _tasks;
  int get unsyncedCount =>
      _tasks.where((task) => task.isSynced == false).length;

  // =========================
  // AUTH FLOW
  // =========================

  Future<void> checkSession() async {
    _isAuthLoading = true;
    notifyListeners();

    final session = await _apiService.loadSession();
    if (session != null) {
      _isAuthenticated = true;
      _email = session['email'];
      _userId = session['userId'];
      await loadTasksOfflineFirst();
    }

    _isAuthLoading = false;
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _errorMessage = null;
    _isAuthLoading = true;
    notifyListeners();

    final result = await _apiService.login(email, password);

    _isAuthLoading = false;

    if (result != null) {
      _isAuthenticated = true;
      _email = result['user']['email'];
      _userId = result['user']['id'];
      await loadTasksOfflineFirst();
      notifyListeners();
      return true;
    } else {
      _errorMessage = 'Login gagal. Periksa email dan password.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> register(String email, String password) async {
    _errorMessage = null;
    _isAuthLoading = true;
    notifyListeners();

    final result = await _apiService.register(email, password);

    _isAuthLoading = false;

    if (result != null) {
      _isAuthenticated = true;
      _email = result['user']['email'];
      _userId = result['user']['id'].toString();
      await loadTasksOfflineFirst();
      notifyListeners();
      return true;
    } else {
      _errorMessage = 'Registrasi gagal. Coba email lain.';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _apiService.logout();
    await _localDb.clearAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingDeletionsKey);
    _isAuthenticated = false;
    _email = null;
    _userId = null;
    _tasks = [];
    notifyListeners();
  }

  // =========================
  // TASK OPERATIONS (OFFLINE-FIRST)
  // =========================

  Future<void> _addPendingDeletion(int serverId) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(_pendingDeletionsKey) ?? [];
    if (!pending.contains(serverId.toString())) {
      pending.add(serverId.toString());
      await prefs.setStringList(_pendingDeletionsKey, pending);
    }
  }

  Future<void> loadTasksOfflineFirst() async {
    if (_userId == null || _isSyncing) return;

    _isSyncing = true;
    _isTaskLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // TAHAP 0: SINKRONKAN PENGHAPUSAN
      final prefs = await SharedPreferences.getInstance();
      final pendingDeletions = prefs.getStringList(_pendingDeletionsKey) ?? [];
      List<String> successfulDeletions = [];

      if (pendingDeletions.isNotEmpty) {
        for (final idStr in pendingDeletions) {
          try {
            if (await _apiService.deleteTask(int.parse(idStr))) {
              successfulDeletions.add(idStr);
            }
          } catch (e) { /* Abaikan jika gagal, coba lagi nanti */ }
        }
        if (successfulDeletions.isNotEmpty) {
          final updatedPending = List<String>.from(pendingDeletions)
            ..removeWhere((id) => successfulDeletions.contains(id));
          await prefs.setStringList(_pendingDeletionsKey, updatedPending);
        }
      }

      // TAHAP 1: UPLOAD PERUBAHAN LOKAL
      final localTasks = await _localDb.getAllTasks();
      final unsyncedTasks = localTasks.where((t) => !t.isSynced).toList();

      for (final taskToSync in unsyncedTasks) {
        try {
          if (taskToSync.serverId == null) {
            final created = await _apiService.createTask(taskToSync);
            if (created != null) {
              await _localDb.updateTask(taskToSync.copyWith(
                serverId: created.serverId,
                isSynced: true,
                createdAt: created.createdAt,
              ));
            }
          } else {
            if (await _apiService.updateTask(taskToSync)) {
              await _localDb.updateTask(taskToSync.copyWith(isSynced: true));
            }
          }
        } catch (e) { /* Abaikan */ }
      }

      // TAHAP 2: DOWNLOAD DATA TERBARU
      final remoteTasks = await _apiService.getTasks();
      await _localDb.replaceAllTasks(remoteTasks.map((t) => t.copyWith(userId: _userId!, isSynced: true)).toList());

      // TAHAP 3: TAMPILKAN DATA FINAL
      _tasks = await _localDb.getAllTasks();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Gagal sinkronisasi. Menampilkan data lokal.';
      _tasks = await _localDb.getAllTasks();
    } finally {
      _isSyncing = false;
      _isTaskLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addTask(String title, String description) async {
    if (_userId == null) return false;
    _errorMessage = null;

    final localTask = Task(
      title: title,
      description: description,
      userId: _userId!,
      completed: false,
      isSynced: false,
      createdAt: DateTime.now(),
    );

    final localId = await _localDb.insertTask(localTask);
    _tasks.insert(0, localTask.copyWith(localId: localId));
    notifyListeners();

    // Coba sinkronisasi di background
    loadTasksOfflineFirst();
    return true;
  }

  Future<bool> toggleTask(Task task) async {
    final updatedLocal = task.copyWith(completed: !task.completed, isSynced: false);
    await _localDb.updateTask(updatedLocal);
    final index = _tasks.indexWhere((t) => t.localId == task.localId);
    if (index != -1) {
      _tasks[index] = updatedLocal;
      notifyListeners();
    }
    
    // Coba sinkronisasi di background
    loadTasksOfflineFirst();
    return true;
  }

  Future<void> deleteTask(Task task) async {
    if (task.localId == null) return;

    final serverId = task.serverId;

    // Hapus dari UI dan DB Lokal
    _tasks.removeWhere((t) => t.localId == task.localId);
    await _localDb.deleteTask(task.localId!);
    notifyListeners();

    // Jika task sudah ada di server, tambahkan ke antrean penghapusan
    if (serverId != null) {
      await _addPendingDeletion(serverId);
    }

    // Coba sinkronisasi di background
    loadTasksOfflineFirst();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
