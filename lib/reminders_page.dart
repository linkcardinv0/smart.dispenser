import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'ai_service.dart';
import 'notification_service.dart';
import 'main.dart'; // Mengakses instance global 'supabase'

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
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Delete medication?',
            style: TextStyle(color: Colors.white)),
        content: Text(
          'Remove $medName from Slot $slotNumber? Its reminder will be '
          'stopped and the slot becomes free again.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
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
          backgroundColor: const Color(0xFF00B4D8),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete medication: $e'),
          backgroundColor: Colors.redAccent,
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
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF00B4D8),
              onPrimary: Colors.white,
              surface: Color(0xFF1E293B),
            ),
          ),
          child: child!,
        );
      },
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
            backgroundColor: const Color(0xFF00B4D8),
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
            backgroundColor: Colors.redAccent,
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
          backgroundColor: Colors.orangeAccent,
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
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0284C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _medsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Error loading schedule: ${snapshot.error}',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: Color(0xFF00B4D8)),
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

            return SingleChildScrollView(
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
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildInteractionCheckerCard(medications),
                  const SizedBox(height: 20),
                  const Text(
                    'Daily Dispensing Schedules',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF00B4D8),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(4, (index) {
                    final slotNumber = index + 1;
                    final slotData = slotsData[slotNumber];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10.0),
                      child: _buildSlotScheduleRow(
                        slotNumber: slotNumber,
                        slotData: slotData,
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF00B4D8).withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    color: Color(0xFF00B4D8),
                    size: 24,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'AI Drug Interaction Scanner',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Evaluates cross-medication risks between all active slots in Supabase using AI.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isAnalyzing
                      ? null
                      : () => _runInteractionCheck(medications),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00B4D8),
                    foregroundColor: Colors.white,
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
                            color: Colors.white,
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
                const Divider(color: Colors.white12, height: 24),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF00B4D8).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _interactionResult!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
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

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFF00B4D8).withValues(alpha: 0.2),
                child: Text(
                  'S$slotNumber',
                  style: const TextStyle(
                    color: Color(0xFF00B4D8),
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
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      dosageInfo,
                      style: const TextStyle(
                        color: Colors.white54,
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
                      color: Colors.redAccent, size: 22),
                  onPressed: () => _deleteMedication(slotNumber, slotData),
                ),
              OutlinedButton.icon(
                onPressed: () => _selectTime(slotNumber, slotData),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF00B4D8),
                  side: const BorderSide(color: Color(0xFF00B4D8)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.access_time_rounded, size: 16),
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
        ),
      ),
    );
  }
}