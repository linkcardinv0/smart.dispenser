import 'dart:async';
import 'package:flutter/material.dart';
import 'ai_service.dart';
import 'notification_service.dart';
import 'main.dart'; // Mengakses instance global 'supabase'
import 'app_theme.dart';

class RemindersPage extends StatefulWidget {
  final String dispenserId;

  const RemindersPage({
    super.key,
    this.dispenserId = 'dispensers_01',
  });

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  bool _isAnalyzing = false;
  String? _interactionResult;

  // Baca 'medications' setiap 5 saat (tak bergantung pada Supabase Realtime)
  late final Stream<List<Map<String, dynamic>>> _medsStream = _pollMeds();

  Stream<List<Map<String, dynamic>>> _pollMeds() async* {
    final uid = supabase.auth.currentUser?.id ?? '';
    while (true) {
      final data = await supabase
          .from('medications')
          .select()
          .eq('user_id', uid);
      yield List<Map<String, dynamic>>.from(data);
      _wake = Completer<void>();
      await Future.any([
        Future.delayed(const Duration(seconds: 5)),
        _wake!.future,
      ]);
    }
  }

  Completer<void>? _wake;
  void _refreshNow() {
    final w = _wake;
    if (w != null && !w.isCompleted) w.complete();
  }

  bool _isRealMedName(String? name) {
    final n = name?.trim() ?? '';
    return n.isNotEmpty && n != 'Empty' && n != 'Unassigned';
  }

  Future<void> _deleteMedication(
      int slotNumber, Map<String, dynamic>? slotData) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    final medName = slotData?['medication_name']?.toString().trim() ?? '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        title: const Text('Delete medication?',
            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
        content: Text(
          'Remove $medName from Slot $slotNumber? Its reminder will be '
          'stopped and the slot becomes free again.',
          style: const TextStyle(color: AppColors.inkSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(
                    color: AppColors.danger, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      // Remove every row for this slot (including duplicates)
      await supabase
          .from('medications')
          .delete()
          .eq('user_id', user.id)
          .eq('slot_number', slotNumber);

      // Stop the Raspberry Pi from auto-dispensing this slot
      await supabase
          .from('jadual_ubat')
          .update({'status_aktif': false}).eq(
              'motor_pilihan', slotNumber.toString());

      // Cancel the phone alarm for this slot
      try {
        await NotificationService().cancelMedicationAlarm(id: 1000 + slotNumber);
      } catch (_) {}

      _refreshNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Slot $slotNumber is now free.'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete medication: $e'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // Jadual lalai jika tiada tetapan masa disimpan di Supabase (4 Slot Carousel)
  final Map<int, TimeOfDay> _defaultSchedules = {
    1: const TimeOfDay(hour: 8, minute: 0),
    2: const TimeOfDay(hour: 12, minute: 0),
    3: const TimeOfDay(hour: 18, minute: 0),
    4: const TimeOfDay(hour: 21, minute: 0),
  };

  // Fungsi menukar TimeOfDay kepada string "HH:mm" untuk Supabase
  String _formatTimeOfDayToString(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  // Fungsi menukar string "HH:mm" dari Supabase kepada TimeOfDay
  TimeOfDay _parseStringToTimeOfDay(String? timeStr, TimeOfDay fallback) {
    if (timeStr == null || !timeStr.contains(':')) return fallback;
    try {
      final parts = timeStr.split(':');
      return TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      );
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _selectTime(
      int slotNumber, Map<String, dynamic>? slotData) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final currentTime = _parseStringToTimeOfDay(
      slotData?['scheduled_time']?.toString(),
      _defaultSchedules[slotNumber]!,
    );

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: currentTime,
    );

    if (picked != null) {
      final formattedTimeString = _formatTimeOfDayToString(picked);

      try {
        // ==========================================
        // LANGKAH 1: Kemas kini jadual 'medications'
        // last_notified_on di-reset supaya masa baru boleh
        // mencetuskan notifikasi push hari ini juga.
        // ==========================================
        if (slotData != null && slotData['id'] != null) {
          await supabase.from('medications').update({
            'scheduled_time': formattedTimeString,
            'last_notified_on': null,
          }).eq('id', slotData['id']);
        } else {
          await supabase.from('medications').insert({
            'user_id': user.id,
            'slot_number': slotNumber,
            'medication_name': 'Empty',
            'dosage': '1 Pill',
            'scheduled_time': formattedTimeString,
          });
        }

        // ==========================================
        // LANGKAH 2: Sinkronkan ke 'jadual_ubat' (Untuk Raspberry Pi Auto-Dispense & FCM)
        // ==========================================
        final existingJadual = await supabase
            .from('jadual_ubat')
            .select()
            .eq('motor_pilihan', slotNumber.toString())
            .maybeSingle();

        if (existingJadual != null) {
          await supabase.from('jadual_ubat').update({
            'masa': formattedTimeString,
            'status_aktif': true,
          }).eq('id', existingJadual['id']);
        } else {
          await supabase.from('jadual_ubat').insert({
            'motor_pilihan': slotNumber.toString(),
            'masa': formattedTimeString,
            'status_aktif': true,
          });
        }

        final medicationName =
            slotData?['medication_name']?.toString().trim() ?? '';

        // LANGKAH 3: Jadualkan semula SEMUA alarm daripada pangkalan data
        // (masa baharu sudah disimpan di Langkah 1)
        await NotificationService().syncFromDatabase();

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              medicationName.isNotEmpty &&
                      medicationName != 'Empty' &&
                      medicationName != 'Unassigned'
                  ? 'Reminder for $medicationName scheduled daily at ${picked.format(context)}'
                  : 'Slot $slotNumber time saved. Add a medication to activate the reminder.',
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to save the schedule or schedule the notification: $e',
            ),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _runInteractionCheck(List<dynamic> medications) async {
    List<String> activeMeds = [];

    for (var med in medications) {
      final name = med['medication_name']?.toString().trim() ?? '';
      if (name.isNotEmpty && name != 'Empty' && name != 'Unassigned') {
        activeMeds.add(name);
      }
    }

    if (activeMeds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please add at least one active medication to a slot first.',
          ),
          backgroundColor: AppColors.amber,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _interactionResult = null;
    });

    final result = await AIService.checkDrugInteractions(activeMeds);

    if (!mounted) return;
    setState(() {
      _isAnalyzing = false;
      _interactionResult = result.trim().isNotEmpty
          ? result
          : 'Drug interaction check is not available right now. Please consult a doctor or pharmacist about your medication combination.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: AppColors.bg,
      child: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _medsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Error loading schedule: ${snapshot.error}',
                  style: const TextStyle(color: AppColors.danger),
                ),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            final medications = snapshot.data ?? [];

            final Map<int, Map<String, dynamic>?> slotsData = {
              1: null,
              2: null,
              3: null,
              4: null,
            };

            // Jika ada baris pendua untuk satu slot, utamakan yang ada nama ubat sebenar
            bool isRealMed(Map<String, dynamic> m) {
              final n = m['medication_name']?.toString().trim() ?? '';
              return n.isNotEmpty && n != 'Empty' && n != 'Unassigned';
            }

            for (var med in medications) {
              final slotNum = med['slot_number'] as int?;
              if (slotNum != null && slotNum >= 1 && slotNum <= 4) {
                final current = slotsData[slotNum];
                if (current == null || isRealMed(med) || !isRealMed(current)) {
                  slotsData[slotNum] = med;
                }
              }
            }

            return SmoothScrollView(
              padding: const EdgeInsets.only(
                top: 70,
                left: 20,
                right: 20,
                bottom: 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Safety & Smart Reminders',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FadeSlideIn(
                    index: 0,
                    child: _buildInteractionCheckerCard(medications),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Daily Dispensing Schedules',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDeep,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(4, (index) {
                    final slotNumber = index + 1;
                    final slotData = slotsData[slotNumber];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10.0),
                      child: FadeSlideIn(
                        index: index + 1,
                        child: _buildSlotScheduleRow(
                          slotNumber: slotNumber,
                          slotData: slotData,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildInteractionCheckerCard(List<dynamic> medications) {
    return AppCard(
      lift: false,
      padding: const EdgeInsets.all(20),
      borderColor: AppColors.primary.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: AppColors.primary,
                size: 24,
              ),
              SizedBox(width: 10),
              Text(
                'AI Drug Interaction Scanner',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Evaluates cross-medication risks between all active slots in Supabase using AI.',
            style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isAnalyzing
                  ? null
                  : () => _runInteractionCheck(medications),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isAnalyzing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onPrimary,
                      ),
                    )
                  : const Icon(Icons.auto_awesome, size: 20),
              label: Text(
                _isAnalyzing
                    ? 'Scanning Medications...'
                    : 'CHECK ALL SLOT INTERACTIONS',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          if (_interactionResult != null) ...[
            const Divider(color: AppColors.divider, height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.fieldFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _interactionResult!,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSlotScheduleRow({
    required int slotNumber,
    required Map<String, dynamic>? slotData,
  }) {
    final medName =
        slotData?['medication_name']?.toString().trim() ?? 'Unassigned';
    final dosageInfo =
        slotData?['dosage']?.toString().trim() ?? 'No inventory data';

    final displayTime = _parseStringToTimeOfDay(
      slotData?['scheduled_time']?.toString(),
      _defaultSchedules[slotNumber]!,
    );

    return AppCard(
      lift: false,
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              'S$slotNumber',
              style: const TextStyle(
                color: AppColors.primaryDeep,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medName.isEmpty ? 'Slot $slotNumber' : medName,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                Text(
                  dosageInfo,
                  style: const TextStyle(
                    color: AppColors.inkMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (_isRealMedName(slotData?['medication_name']?.toString()))
            IconButton(
              tooltip: 'Delete medication',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.danger, size: 22),
              onPressed: () => _deleteMedication(slotNumber, slotData),
            ),
          OutlinedButton.icon(
            onPressed: () => _selectTime(slotNumber, slotData),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryDeep,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            icon: const Icon(Icons.access_time_rounded,
                color: AppColors.primary, size: 16),
            label: Text(
              displayTime.format(context),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}