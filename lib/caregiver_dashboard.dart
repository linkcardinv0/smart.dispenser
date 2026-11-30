import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart'; // Mengakses instance global 'supabase'
import 'drugs_header_bar.dart';
import 'web_push_service.dart';
import 'app_theme.dart';

/// 'HH:MM' (24 jam) -> '4:40 PM'
String _fmtTime(dynamic raw) {
  final s = raw?.toString() ?? '';
  final p = s.split(':');
  if (p.length < 2) return '--:--';
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return '--:--';
  final suffix = h >= 12 ? 'PM' : 'AM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

// ======================= SENARAI PESAKIT =======================

class CaregiverDashboard extends StatefulWidget {
  const CaregiverDashboard({super.key});

  @override
  State<CaregiverDashboard> createState() => _CaregiverDashboardState();
}

class _CaregiverDashboardState extends State<CaregiverDashboard> {
  List<Map<String, dynamic>> _patients = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final links = await supabase
          .from('caregiver_links')
          .select('patient_id')
          .eq('caregiver_id', user.id);

      final ids = links.map((e) => e['patient_id'] as String).toList();

      List<Map<String, dynamic>> patients = [];
      if (ids.isNotEmpty) {
        final rows = await supabase
            .from('profiles')
            .select('id, full_name, phone_number, age_gender, medical_conditions')
            .inFilter('id', ids);
        patients = List<Map<String, dynamic>>.from(rows);
      }
      if (!mounted) return;
      setState(() => _patients = patients);
    } catch (e) {
      debugPrint('Gagal muat pesakit: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _enableNotifications() async {
    if (!kIsWeb) {
      _snack('Phone notifications for caregivers work in the web app. On iPhone, add it to the Home Screen and open it from the icon.');
      return;
    }
    // Mesti panggilan pertama dalam tap (syarat iOS)
    final ok = await enableWebPush();
    _snack(ok
        ? 'Notifications enabled on this device'
        : 'Not enabled. On iPhone, first Add to Home Screen, open the app from the icon, then try again.');
  }

  Future<void> _showLinkDialog() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        title: const Text('Pautkan Pesakit',
            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan kod jemputan 6 aksara daripada pesakit (ada dalam Settings akaun pesakit).',
              style: TextStyle(color: AppColors.inkSoft, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              style: const TextStyle(
                  color: AppColors.ink, fontSize: 20, letterSpacing: 4),
              decoration: const InputDecoration(
                counterText: '',
                hintText: 'ABC123',
                hintStyle: TextStyle(color: AppColors.inkFaint),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.border)),
                focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: AppColors.primary)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('BATAL',
                style: TextStyle(color: AppColors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('PAUTKAN',
                style: TextStyle(
                    color: AppColors.primaryDeep, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    controller.dispose();

    if (code == null || code.isEmpty) return;

    try {
      final name = await supabase.rpc('link_patient', params: {'p_code': code});
      _snack('Berjaya dipautkan dengan $name');
      await _load();
    } on PostgrestException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Gagal memautkan pesakit. Cuba lagi.');
    }
  }

  Future<void> _unlink(Map<String, dynamic> patient) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        title: const Text('Putuskan pautan?',
            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
        content: Text(
          'Anda tidak lagi boleh melihat data ${patient['full_name'] ?? 'pesakit ini'}.',
          style: const TextStyle(color: AppColors.inkSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('BATAL',
                style: TextStyle(color: AppColors.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('PUTUSKAN',
                style: TextStyle(
                    color: AppColors.danger, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      await supabase
          .from('caregiver_links')
          .delete()
          .eq('caregiver_id', user.id)
          .eq('patient_id', patient['id']);
      await _load();
    } catch (_) {
      _snack('Gagal memutuskan pautan.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBodyBehindAppBar: true,
      appBar: DrugsHeaderBar(onSignOut: () => supabase.auth.signOut()),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showLinkDialog,
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        elevation: 2,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Pautkan Pesakit'),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        color: AppColors.bg,
        child: SafeArea(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(
                  top: 70, left: 20, right: 20, bottom: 100),
              children: [
                const Text(
                  'Pesakit Saya',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Anda boleh melihat ubat dan sejarah dispense (baca sahaja).',
                  style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                FadeSlideIn(
                  index: 0,
                  child: AppCard(
                    lift: false,
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.notifications_active,
                          color: AppColors.primary),
                      title: const Text(
                        'Enable Phone Notifications',
                        style: TextStyle(
                            color: AppColors.ink, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Get an alert when your linked patients are due for their medication',
                        style:
                            TextStyle(color: AppColors.inkMuted, fontSize: 11),
                      ),
                      onTap: _enableNotifications,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(
                        child:
                            CircularProgressIndicator(color: AppColors.primary)),
                  )
                else if (_patients.isEmpty)
                  const FadeSlideIn(
                    index: 1,
                    child: AppCard(
                      lift: false,
                      padding: EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(Icons.group_add_outlined,
                              color: AppColors.primary, size: 40),
                          SizedBox(height: 12),
                          Text(
                            'Belum ada pesakit dipautkan.',
                            style: TextStyle(
                                color: AppColors.ink,
                                fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Minta kod jemputan daripada pesakit, kemudian tekan "Pautkan Pesakit".',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppColors.inkMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._patients.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final p = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FadeSlideIn(
                        index: idx + 1,
                        child: AppCard(
                          lift: false,
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            leading: const CircleAvatar(
                              backgroundColor: AppColors.primary,
                              child: Icon(Icons.person,
                                  color: AppColors.onPrimary),
                            ),
                            title: Text(
                              (p['full_name'] ?? 'Pesakit').toString(),
                              style: const TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              [
                                p['age_gender'],
                                p['phone_number'],
                              ]
                                  .where((e) =>
                                      e != null && e.toString().isNotEmpty)
                                  .join('  •  '),
                              style: const TextStyle(
                                  color: AppColors.inkMuted, fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.link_off_rounded,
                                  color: AppColors.inkMuted),
                              onPressed: () => _unlink(p),
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PatientDetailPage(
                                  patientId: p['id'] as String,
                                  patientName:
                                      (p['full_name'] ?? 'Pesakit').toString(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ======================= BUTIRAN PESAKIT (BACA SAHAJA) =======================

class PatientDetailPage extends StatefulWidget {
  final String patientId;
  final String patientName;

  const PatientDetailPage({
    super.key,
    required this.patientId,
    required this.patientName,
  });

  @override
  State<PatientDetailPage> createState() => _PatientDetailPageState();
}

class _PatientDetailPageState extends State<PatientDetailPage> {
  List<Map<String, dynamic>> _meds = [];
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        supabase
            .from('medications')
            .select('medication_name, dosage, slot_number, scheduled_time')
            .eq('user_id', widget.patientId)
            .order('slot_number', ascending: true),
        supabase
            .from('pill_logs')
            .select('medication_name, status, dispensed_at')
            .eq('user_id', widget.patientId)
            .order('dispensed_at', ascending: false)
            .limit(30),
      ]);
      if (!mounted) return;
      setState(() {
        _meds = List<Map<String, dynamic>>.from(results[0]);
        _logs = List<Map<String, dynamic>>.from(results[1]);
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memuatkan data.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isRealMed(Map<String, dynamic> m) {
    final n = m['medication_name']?.toString().trim() ?? '';
    return n.isNotEmpty && n != 'Empty' && n != 'Unassigned';
  }

  @override
  Widget build(BuildContext context) {
    final meds = _meds.where(_isRealMed).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        title: Text(widget.patientName),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger))
            else ...[
              const Text('Jadual Ubat',
                  style: TextStyle(
                      color: AppColors.primaryDeep,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              if (meds.isEmpty)
                const AppCard(
                  lift: false,
                  child: Text('Tiada ubat didaftarkan.',
                      style: TextStyle(color: AppColors.inkMuted)),
                )
              else
                ...meds.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      lift: false,
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primarySoft,
                          child: Text('S${m['slot_number']}',
                              style: const TextStyle(
                                  color: AppColors.primaryDeep,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ),
                        title: Text(
                          (m['medication_name'] ?? '').toString(),
                          style: const TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          (m['dosage'] ?? '').toString(),
                          style: const TextStyle(color: AppColors.inkMuted),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            border: Border.all(
                                color:
                                    AppColors.primary.withValues(alpha: 0.4)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _fmtTime(m['scheduled_time']),
                            style: const TextStyle(
                                color: AppColors.primaryDeep,
                                fontSize: 12,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              const Text('Sejarah Dispense',
                  style: TextStyle(
                      color: AppColors.primaryDeep,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              if (_logs.isEmpty)
                const AppCard(
                  lift: false,
                  child: Text('Belum ada rekod dispense.',
                      style: TextStyle(color: AppColors.inkMuted)),
                )
              else
                ..._logs.map((log) {
                  final status = log['status']?.toString() ?? '';
                  final time = log['dispensed_at'] != null
                      ? DateTime.parse(log['dispensed_at'].toString())
                          .toLocal()
                          .toString()
                          .substring(0, 16)
                      : '';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      lift: false,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (log['medication_name'] ?? 'Ubat')
                                      .toString(),
                                  style: const TextStyle(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text('Status: $status',
                                    style: const TextStyle(
                                        color: AppColors.primaryDeep,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          Text(time,
                              style: const TextStyle(
                                  color: AppColors.inkMuted, fontSize: 10)),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}