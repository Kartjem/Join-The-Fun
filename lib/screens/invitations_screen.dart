import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../providers/game_provider.dart';
import '../models/game_invitation.dart';
import '../widgets/invitation_card.dart';

class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({super.key});

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final gameProvider = Provider.of<GameProvider>(context, listen: false);
      gameProvider.getInvitations();

      _refreshTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (mounted) {
          gameProvider.getInvitations();
        }
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invitations'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Received'),
            Tab(text: 'Sent'),
          ],
        ),
      ),
      body: Consumer<GameProvider>(
        builder: (context, gameProvider, child) {
          final invitations = gameProvider.invitations;
          final receivedInvitations = invitations
              .where((inv) => !_isOutgoingInvitation(inv))
              .toList();
          final sentInvitations = invitations
              .where((inv) => _isOutgoingInvitation(inv))
              .toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _buildInvitationsList(receivedInvitations, false),
              _buildInvitationsList(sentInvitations, true),
            ],
          );
        },
      ),
    );
  }

  Widget _buildInvitationsList(
    List<GameInvitation> invitations,
    bool isOutgoing,
  ) {
    if (invitations.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isOutgoing ? Icons.send : Icons.inbox,
              size: 64,
              color: Theme.of(context).disabledColor,
            ),
            const SizedBox(height: 16),
            Text(
              isOutgoing ? 'No sent invitations' : 'No received invitations',
              style: TextStyle(color: Theme.of(context).disabledColor),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: invitations.length,
      itemBuilder: (context, index) {
        final invitation = invitations[index];
        return InvitationCard(
          invitation: invitation,
          isOutgoing: isOutgoing,
          onAccept: invitation.status == InvitationStatus.pending && !isOutgoing
              ? () => _respondToInvitation(invitation, true)
              : null,
          onDecline:
              invitation.status == InvitationStatus.pending && !isOutgoing
              ? () => _respondToInvitation(invitation, false)
              : null,
        );
      },
    );
  }

  bool _isOutgoingInvitation(GameInvitation invitation) {
    // Always returns false; sent invitations tab will always be empty.
    // To properly support outgoing invitations, implement logic here based on the current user.
    return false;
  }

  void _respondToInvitation(GameInvitation invitation, bool accept) async {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);

    await gameProvider.respondToInvitation(
      invitationId: invitation.id,
      accept: accept,
    );

    if (accept) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invitation accepted! Starting game...'),
          backgroundColor: Colors.green,
        ),
      );

      await Future.delayed(const Duration(milliseconds: 1500));

      if (mounted && gameProvider.currentGame != null) {
        Navigator.of(context).pushReplacementNamed('/game');
      }
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invitation declined')));
    }
  }
}