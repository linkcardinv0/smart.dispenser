import 'package:flutter/material.dart';
import 'main.dart'; // Mengakses instance global 'supabase'
import 'app_theme.dart';

class PillLogsSheet extends StatelessWidget {
  const PillLogsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;

    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: AppColors.hoverShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.history_rounded,
                      color: AppColors.primary, size: 24),
                  SizedBox(width: 10),
                  Text(
                    'Dispensing History Logs',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded,
                    color: AppColors.inkMuted),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(color: AppColors.divider, height: 20),

          // StreamBuilder dari jadual 'pill_logs' Supabase
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: supabase
                  .from('pill_logs')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', user?.id ?? '')
                  .order('dispensed_at', ascending: false),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Error loading logs: ${snapshot.error}',
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                final logs = snapshot.data ?? [];

                if (logs.isEmpty) {
                  return const Center(
                    child: Text(
                      'No dispensing history recorded yet.',
                      style: TextStyle(color: AppColors.inkMuted),
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];
                    final medName =
                        log['medication_name']?.toString() ?? 'Medication';
                    final statusStr =
                        log['status']?.toString() ?? 'DISPENSED';
                    final String timeStr = log['dispensed_at'] != null
                        ? DateTime.parse(log['dispensed_at'].toString())
                            .toLocal()
                            .toString()
                            .substring(0, 16)
                        : 'Just now';

                    final bool isVision = statusStr.contains('Vision') ||
                        statusStr.contains('TAKEN');
                    final Color accent =
                        isVision ? AppColors.primary : AppColors.amber;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.fieldFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: accent.withValues(alpha: 0.14),
                            child: Icon(
                              isVision
                                  ? Icons.remove_red_eye
                                  : Icons.touch_app,
                              color: accent,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  medName,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Status: $statusStr',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            timeStr,
                            style: const TextStyle(
                              color: AppColors.inkMuted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}