import 'package:flutter/material.dart';
import 'database_service.dart';
import 'app_theme.dart';

class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final payload = ModalRoute.of(context)?.settings.arguments as String? ?? '';
    final parts = payload.split('|');
    final medName = parts.isNotEmpty ? parts[0] : 'Medication';
    final slotInfo = parts.length > 1 ? parts[1] : '';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                children: [
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.alarm_on_rounded,
                      size: 80,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'SMART DISPENSE ALARM',
                    style: TextStyle(
                      color: AppColors.primaryDeep,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    medName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    slotInfo,
                    style: const TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: HoverScale(
                      hoverScale: 1.02,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () async {
                          // Log the dose so caregivers are not alerted for a missed dose
                          if (slotInfo != 'Test') {
                            try {
                              await DatabaseService().addPillLog(
                                medicationName: medName,
                                status: 'TAKEN',
                              );
                            } catch (_) {}
                          }
                          if (context.mounted) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.check_circle_rounded, size: 28),
                        label: const Text(
                          'TAKE DOSE NOW',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: const Text(
                      'Dismiss Alarm',
                      style:
                          TextStyle(color: AppColors.inkMuted, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}