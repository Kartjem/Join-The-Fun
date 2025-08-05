// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/game_provider.dart';
import '../services/user_service.dart';
import '../models/user.dart';
import '../widgets/user_search_card.dart';

class FindOpponentScreen extends StatefulWidget {
  const FindOpponentScreen({super.key});

  @override
  State<FindOpponentScreen> createState() => _FindOpponentScreenState();
}

class _FindOpponentScreenState extends State<FindOpponentScreen> {
  final _searchController = TextEditingController();
  UserService? _userService;
  List<User> _searchResults = [];
  bool _isSearching = false;
  String? _loadingUserId;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _userService = UserService(authProvider.authService);
    _loadOnlineUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find Opponent'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search by username or email',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadOnlineUsers();
                        },
                      )
                    : null,
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          if (_isSearching)
            const Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          Expanded(
            child: _searchResults.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: Theme.of(context).disabledColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _searchController.text.isEmpty
                              ? 'No online players found'
                              : 'No users found',
                          style: TextStyle(
                            color: Theme.of(context).disabledColor,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final user = _searchResults[index];
                      return UserSearchCard(
                        user: user,
                        isLoading: _loadingUserId == user.id,
                        onInvite: () => _showInviteDialog(user),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _onSearchChanged(String query) {
    if (query.isEmpty) {
      _loadOnlineUsers();
    } else {
      _searchUsers(query);
    }
  }

  Future<void> _searchUsers(String query) async {
    if (_userService == null) return;

    setState(() {
      _isSearching = true;
    });

    try {
      final results = await _userService!.searchUsers(query);
      final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
      
      setState(() {
        _searchResults = results.where((user) => user.id != currentUser?.id).toList();
        _isSearching = false;
      });
    } catch (e) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to search users'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadOnlineUsers() async {
    if (_userService == null) return;

    setState(() {
      _isSearching = true;
    });

    try {
      final results = await _userService!.searchUsers('');
      final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
      
      setState(() {
        _searchResults = results.where((user) => user.id != currentUser?.id).toList();
        _isSearching = false;
      });
    } catch (e) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
    }
  }

  void _showInviteDialog(User user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Invite ${user.username}'),
        content: const Text('Select game duration:'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _sendInvitation(user, 5);
            },
            child: const Text('5 Minutes'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _sendInvitation(user, 10);
            },
            child: const Text('10 Minutes'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _sendInvitation(user, 15);
            },
            child: const Text('15 Minutes'),
          ),
        ],
      ),
    );
  }

  void _sendInvitation(User user, int duration) {
    setState(() {
      _loadingUserId = user.id;
    });

    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    gameProvider.sendInvitation(
      toUserId: user.id,
      gameDurationMinutes: duration,
    );

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          _loadingUserId = null;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Invitation sent to ${user.username}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    });
  }
}
