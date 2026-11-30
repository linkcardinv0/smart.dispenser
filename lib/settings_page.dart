import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart'; // Mengakses instance global 'supabase'
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'web_push_service.dart';
import 'notification_service.dart';
import 'App_theme.dart';

class SettingsPage extends StatefulWidget {
  final User? user;

  const SettingsPage({super.key, required this.user});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _pushNotifications = true;
  bool _soundAlerts = true;
  bool _biometricUnlock = false;

  late final Future<String?> _inviteFuture = _loadInviteCode();

  Future<String?> _loadInviteCode() async {
    if (widget.user == null) return null;
    try {
      final r = await supabase.rpc('get_my_invite_code');
      return r as String?;
    } catch (_) {
      return null;
    }
  }

  static const TextStyle _titleStyle =
      TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600);
  static const TextStyle _subtitleStyle =
      TextStyle(color: AppColors.inkMuted, fontSize: 12);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: AppColors.bg,
      child: SafeArea(
        child: SmoothScrollView(
          padding:
              const EdgeInsets.only(top: 70, left: 20, right: 20, bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Settings & Preferences',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 16),
              AppCard(
                lift: false,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    SwitchListTile(
                      value: _pushNotifications,
                      activeThumbColor: AppColors.primary,
                      title: const Text('Push Notifications',
                          style: _titleStyle),
                      subtitle: const Text('Reminders for pill dispensing',
                          style: _subtitleStyle),
                      onChanged: (val) =>
                          setState(() => _pushNotifications = val),
                    ),
                    const Divider(color: AppColors.divider, height: 1),
                    SwitchListTile(
                      value: _soundAlerts,
                      activeThumbColor: AppColors.primary,
                      title: const Text('Sound Alerts', style: _titleStyle),
                      subtitle: const Text('Play sound on low pill inventory',
                          style: _subtitleStyle),
                      onChanged: (val) => setState(() => _soundAlerts = val),
                    ),
                    const Divider(color: AppColors.divider, height: 1),
                    SwitchListTile(
                      value: _biometricUnlock,
                      activeThumbColor: AppColors.primary,
                      title: const Text('Biometric Security',
                          style: _titleStyle),
                      subtitle: const Text('Require FaceID / Fingerprint',
                          style: _subtitleStyle),
                      onChanged: (val) =>
                          setState(() => _biometricUnlock = val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppCard(
                lift: false,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.notifications_active,
                      color: AppColors.primary),
                  title: const Text('Enable Phone Reminders',
                      style: _titleStyle),
                  subtitle: const Text(
                    'Tap once to receive medication alerts on this device',
                    style: TextStyle(color: AppColors.inkMuted, fontSize: 11),
                  ),
                  onTap: () async {
                    bool ok;
                    if (kIsWeb) {
                      // Mesti panggilan pertama dalam tap (syarat iOS)
                      ok = await enableWebPush();
                    } else {
                      try {
                        await NotificationService().syncFromDatabase();
                        ok = true;
                      } catch (_) {
                        ok = false;
                      }
                    }
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ok
                          ? 'Reminders enabled on this device'
                          : 'Not enabled. On iPhone, first Add to Home Screen, open the app from the icon, then try again.'),
                      backgroundColor: AppColors.primary,
                      behavior: SnackBarBehavior.floating,
                    ));
                  },
                ),
              ),
              const SizedBox(height: 16),
              FutureBuilder<String?>(
                future: _inviteFuture,
                builder: (context, snap) {
                  final code = snap.data;
                  if (code == null || code.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: AppCard(
                      lift: false,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: const Icon(Icons.group_add_rounded,
                            color: AppColors.primary),
                        title: const Text('Caregiver Invite Code',
                            style: _titleStyle),
                        subtitle: Text(
                          code,
                          style: const TextStyle(
                            color: AppColors.primaryDeep,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.copy_rounded,
                              color: AppColors.inkMuted),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: code));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(
                              content: Text('Code copied'),
                              backgroundColor: AppColors.primary,
                              behavior: SnackBarBehavior.floating,
                            ));
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
              AppCard(
                lift: false,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.danger),
                  title: const Text('Log Out',
                      style: TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    widget.user?.email ?? '',
                    style: const TextStyle(
                        color: AppColors.inkMuted, fontSize: 11),
                  ),
                  onTap: () async {
                    await supabase.auth.signOut();
                  },
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}