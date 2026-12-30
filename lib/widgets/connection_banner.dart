import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../provider/auth_provider.dart';
import '../provider/sync_provider.dart';

/// Shows on every screen whether the app is online or offline, and what that means
/// for the user's records.
class WithConnectionBanner extends StatelessWidget {
  final Widget child;
  const WithConnectionBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const ConnectionBanner(),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
        ),
      ],
    );
  }
}

class ConnectionBanner extends ConsumerWidget {
  const ConnectionBanner({super.key});

  static String _entries(int n) => n == 1 ? '1 entry' : '$n entries';

  static String messageFor(SyncState sync, {required bool signedIn}) {
    final waiting = sync.pendingCount;
    if (sync.connection == ConnectionStatus.checking) return 'Checking connection...';
    if (sync.isOffline) {
      final reason = sync.connection == ConnectionStatus.noInternet
          ? 'No internet connection.'
          : 'The DiaCare server cannot be reached.';
      if (!signedIn) return 'Offline. $reason';
      return waiting == 0
          ? 'Offline. $reason New entries are saved on this phone.'
          : 'Offline. $reason ${_entries(waiting)} saved on this phone will upload later.';
    }
    if (!signedIn) return 'Online';
    if (sync.status == SyncStatus.syncing) return 'Online. Syncing with the cloud...';
    if (sync.needsSignIn) {
      return 'Online, but not backed up. Please sign out and sign in again.';
    }
    if (sync.rejectedCount > 0) {
      return 'Online. The server did not accept ${_entries(sync.rejectedCount)}. '
          'Please check for unusual values.';
    }
    if (waiting > 0) return 'Online. ${_entries(waiting)} waiting to upload.';
    return sync.lastSyncTime == null ? 'Online' : 'Online. Everything is saved in the cloud.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncProvider);
    final user = ref.watch(authProvider);
    final needsAttention =
        sync.isOffline || (user != null && (sync.needsSignIn || sync.rejectedCount > 0));
    final color = sync.connection == ConnectionStatus.checking
        ? const Color(0xFF546E7A)
        : needsAttention
        ? const Color(0xFFB23C00)
        : const Color(0xFF1B5E20);

    // Light clock and battery icons on the dark banner
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: color,
        child: InkWell(
          onTap: () async {
            final notifier = ref.read(syncProvider.notifier);
            await notifier.checkConnection();
            if (user?.id != null && ref.read(syncProvider).isOnline) {
              await notifier.manualSync(user!.id!);
            }
          },
          child: SafeArea(
            bottom: false,
            child: Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Row(
                  children: [
                    Icon(
                      sync.isOffline ? Icons.cloud_off : Icons.cloud_queue,
                      size: 15,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        messageFor(sync, signedIn: user != null),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
