import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../core/constants/cv_constants.dart';
import '../../../cv_engine/cv_providers.dart';
import '../../../cv_engine/fatigue_scorer.dart';
import '../../../shared/widgets/camera_active_badge.dart';
import '../../../shared/widgets/camera_preview_view.dart';
import '../../ai_assistant/data/ai_advice_repository.dart';
import '../../ai_assistant/presentation/ai_advice_card.dart';
import '../../auth/application/auth_controller.dart';
import '../../calibration/application/calibration_controller.dart';
import '../../credits/application/credit_controller.dart';
import '../../credits/domain/credit_models.dart';
import '../../reminders/application/reminder_controller.dart';
import '../application/monitoring_controller.dart';
import '../../../shared/widgets/help_button.dart';
import '../../help/domain/help_content.dart';

/// S-04 Dashboard: tombol Mulai/Stop, BR, jarak, meteran skor, status kredit.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(monitoringControllerProvider);
    final ctrl = ref.read(monitoringControllerProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    final calibrated = ref.watch(calibrationControllerProvider).isComplete;
    final reminders = ref.watch(reminderControllerProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          if (m.cameraActive)
            const CameraActiveBadge()
          // Analyzer tiruan hanya ada di test / VG_SIMULATION (debug), tidak di release.
          else if (m.mode == MonitoringMode.ai && ctrl.canSimulateFatigue)
            const Center(child: SimulationModeBadge()),
          const HelpButton(topic: HelpTopic.dashboard),
          // Logout ada di halaman Pengaturan.
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'calib') {
                await ctrl.stop();
                if (context.mounted) context.go(Routes.calibration);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'calib', child: Text('Kalibrasi ulang')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Halo, ${auth.userName ?? 'Pengguna'} 👋', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(_modeLabel(m), style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                if (m.mode == MonitoringMode.ai && m.cameraActive && !m.paused) ...[
                  const _CameraPreviewCard(),
                  const SizedBox(height: 12),
                ],
                if (m.mode == MonitoringMode.ai && m.facePaused) ...[
                  const _FaceLostBanner(),
                  const SizedBox(height: 12),
                ],
                _ScoreMeter(score: m.fatigueScore, level: m.level, mode: m.mode),
                const SizedBox(height: 16),
                if (m.mode == MonitoringMode.timer)
                  _TimerCard(seconds: m.secondsToNext202020)
                else ...[
                  _MetricsGrid(state: m),
                  if (m.mode == MonitoringMode.ai) ...[
                    const SizedBox(height: 12),
                    _TimerCard(seconds: m.secondsToNext202020, compact: true),
                  ],
                ],
                if (m.mode != MonitoringMode.idle) ...[
                  const SizedBox(height: 12),
                  _FocusCard(state: reminders),
                ],
                const SizedBox(height: 16),
                _StartStopButton(state: m, calibrated: calibrated, ctrl: ctrl),
                if (m.message != null) ...[
                  const SizedBox(height: 12),
                  Text(m.message!, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 16),
                const _CreditCard(),
                if (m.mode == MonitoringMode.ai) ...[
                  const SizedBox(height: 12),
                  AiAdviceCard(
                    metrics: _adviceMetrics(m),
                    emptyHint: 'Tunggu skor kelelahan pertama (±10 detik).',
                  ),
                ],
                // Opsi demo hanya saat memakai DummyFaceAnalyzer.
                if (m.mode != MonitoringMode.idle && ctrl.canSimulateFatigue) ...[
                  const SizedBox(height: 8),
                  _DemoCard(state: m, ctrl: ctrl),
                ],
                if (m.mode == MonitoringMode.ai) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Mesin deteksi: ${m.analyzerName}'
                    '${m.usingRealCamera ? '' : ' • frame tiruan (test/debug)'}'
                    '${m.analysisFps > 0 ? ' • ${m.analysisFps.toStringAsFixed(1)} fps, '
                        '${m.analysisLatencyMs.round()} ms/frame' : ''}',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// §8.9: hanya angka ringkasan dari state pemantauan terakhir.
  static AdviceMetrics? _adviceMetrics(MonitoringState m) => m.fatigueScore == null
      ? null
      : AdviceMetrics(
          fatigueScore: m.fatigueScore!,
          blinkRate: m.blinkRate,
          perclos: m.perclos,
          distanceCm: m.distanceCm,
          screenMinutes: m.screenMinutes.round(),
        );

  String _modeLabel(MonitoringState m) => switch (m.mode) {
        MonitoringMode.idle => 'Pemantauan belum berjalan.',
        MonitoringMode.ai when m.paused => 'Pemantauan AI dijeda.',
        MonitoringMode.ai => m.facePaused
            ? 'Pemantauan AI dijeda — wajah tidak terdeteksi.'
            : 'Pemantauan AI berjalan.',
        MonitoringMode.timer when m.paused => 'Mode Timer dijeda.',
        MonitoringMode.timer when m.waitingForCamera =>
          'Mode Timer 20-20-20 — menunggu kamera tersedia.',
        MonitoringMode.timer => 'Mode Timer 20-20-20 (tanpa kamera).',
      };
}

class _ScoreMeter extends StatelessWidget {
  const _ScoreMeter({required this.score, required this.level, required this.mode});
  final int? score;
  final FatigueLevel? level;
  final MonitoringMode mode;

  Color _color(FatigueLevel? l) => switch (l) {
        FatigueLevel.normal => AppTheme.normal,
        FatigueLevel.waspada => AppTheme.waspada,
        FatigueLevel.lelah => AppTheme.lelah,
        null => Colors.grey,
      };

  @override
  Widget build(BuildContext context) {
    final color = _color(level);
    final label = mode != MonitoringMode.ai
        ? 'Tidak ada data'
        : (level?.label ?? 'Mengumpulkan data...');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            SizedBox(
              width: 110,
              height: 110,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: (score ?? 0) / 100,
                    strokeWidth: 10,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                  Center(
                    child: Text(
                      score?.toString() ?? '--',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Skor Kelelahan Mata'),
                  const SizedBox(height: 4),
                  Text(label,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(color: color, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                      '0–${CvConstants.levelWaspadaMin - 1} Normal • '
                      '${CvConstants.levelWaspadaMin}–${CvConstants.levelLelahMin - 1} Waspada • '
                      '${CvConstants.levelLelahMin}–100 Lelah',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PMT-05: wajah tidak terdeteksi > 10 detik → perhitungan dijeda.
class _FaceLostBanner extends StatelessWidget {
  const _FaceLostBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: ListTile(
        leading: Icon(Icons.face_retouching_off, color: scheme.onErrorContainer),
        title: Text('Wajah tidak terdeteksi',
            style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.bold)),
        subtitle: Text(
          'Perhitungan dijeda. Posisikan wajah di depan kamera untuk melanjutkan.',
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.state});
  final MonitoringState state;

  @override
  Widget build(BuildContext context) {
    String f(double? v, int d) => v == null ? '--' : v.toStringAsFixed(d);
    final tiles = [
      _Metric(icon: Icons.remove_red_eye_outlined, label: 'Blink rate', value: f(state.blinkRate, 1), unit: '/menit'),
      _Metric(icon: Icons.straighten, label: 'Jarak ke layar', value: f(state.distanceCm, 0), unit: 'cm'),
      _Metric(
          icon: Icons.visibility_off_outlined,
          label: 'PERCLOS',
          value: state.perclos == null ? '--' : (state.perclos! * 100).toStringAsFixed(1),
          unit: '%'),
      _Metric(icon: Icons.analytics_outlined, label: 'EAR', value: f(state.ear, 3), unit: ''),
      _Metric(icon: Icons.touch_app_outlined, label: 'Total kedipan', value: '${state.totalBlinks}', unit: ''),
      _Metric(
          icon: Icons.timer_outlined,
          label: 'Menatap layar',
          value: state.mode == MonitoringMode.ai ? state.screenMinutes.toStringAsFixed(1) : '--',
          unit: 'menit'),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 520 ? 3 : 2;
      return GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.5,
        children: tiles,
      );
    });
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.label, required this.value, required this.unit});
  final IconData icon;
  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
            ]),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: value,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              TextSpan(text: ' $unit'),
            ])),
          ],
        ),
      ),
    );
  }
}

class _TimerCard extends StatelessWidget {
  const _TimerCard({required this.seconds, this.compact = false});
  final int seconds;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final mm = (seconds ~/ 60).toString().padLeft(2, '0');
    final ss = (seconds % 60).toString().padLeft(2, '0');
    if (compact) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: const Icon(Icons.landscape_outlined),
          title: const Text('Pengingat 20-20-20 berikutnya'),
          trailing: Text('$mm:$ss',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Text('Pengingat 20-20-20 berikutnya'),
            const SizedBox(height: 8),
            Text('$mm:$ss',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _StartStopButton extends StatelessWidget {
  const _StartStopButton({required this.state, required this.calibrated, required this.ctrl});
  final MonitoringState state;
  final bool calibrated;
  final MonitoringController ctrl;

  /// UC-09: kuota & kredit habis → tawarkan beli kredit atau Mode Timer.
  Future<void> _start(BuildContext context) async {
    final outcome = await ctrl.startAi();
    if (outcome != StartAiOutcome.insufficientCredit || !context.mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kredit tidak cukup'),
        content: const Text('Kuota gratis bulan ini dan saldo kredit sudah habis. '
            'Beli paket kredit untuk memakai Pemantauan AI, atau gunakan Mode Timer '
            '20-20-20 yang gratis tanpa batas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'timer'), child: const Text('Mode Timer')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(context, 'buy'),
            child: const Text('Beli kredit'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'timer') ctrl.useTimerMode();
    if (choice == 'buy') context.go(Routes.credits);
  }

  @override
  Widget build(BuildContext context) {
    if (state.starting) {
      return const FilledButton(onPressed: null, child: Text('Menyiapkan kamera...'));
    }
    if (state.mode != MonitoringMode.idle) {
      // Jeda/Lanjut juga tersedia di menu system tray (S-11).
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: state.paused ? ctrl.resume : ctrl.pause,
              icon: Icon(state.paused ? Icons.play_arrow : Icons.pause),
              label: Text(state.paused ? 'Lanjut' : 'Jeda'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.lelah),
              onPressed: ctrl.stop,
              icon: const Icon(Icons.stop),
              label: const Text('Stop'),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: calibrated ? () => _start(context) : () => context.go(Routes.calibration),
          icon: Icon(calibrated ? Icons.play_arrow : Icons.tune),
          label: Text(calibrated ? 'Mulai Pemantauan AI' : 'Kalibrasi dulu'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: ctrl.useTimerMode,
          icon: const Icon(Icons.timer),
          label: const Text('Mode Timer (tanpa kamera)'),
        ),
        // S-07 Sesi Cek Mata hanya di ponsel (PMT-07).
        if (isMobilePlatform) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: calibrated ? () => context.push(Routes.eyeCheck) : null,
            icon: const Icon(Icons.chrome_reader_mode_outlined),
            label: const Text('Sesi Cek Mata (2 menit)'),
          ),
        ],
      ],
    );
  }
}

/// Status kuota & kredit (S-04); detail di halaman Kredit (S-09).
class _CreditCard extends ConsumerWidget {
  const _CreditCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(creditControllerProvider).status;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(status == null
            ? 'Memuat status kredit...'
            : 'Kuota gratis: ${status.freeQuotaRemaining} hari • Kredit: ${status.balance}'),
        subtitle: Text(switch (status) {
          null => '',
          CreditStatus(todayActive: true) => 'Hari Pemantauan AI hari ini: AKTIF',
          _ => 'Hari Pemantauan AI hari ini: belum aktif',
        }),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(Routes.credits),
      ),
    );
  }
}

/// Ponsel (Android/iOS): Sesi Cek Mata tersedia.
bool get isMobilePlatform =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

/// Tunda & Mode Fokus (UC-15, PNG-06): semua pengingat ditahan selama durasi.
class _FocusCard extends ConsumerWidget {
  const _FocusCard({required this.state});
  final ReminderState state;

  Future<void> _pickDuration(BuildContext context, ReminderController ctrl) async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Mode Fokus'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Semua pengingat ditahan selama durasi yang dipilih.'),
          ),
          for (final m in CvConstants.focusOptionsMin)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m),
              child: Text('$m menit'),
            ),
        ],
      ),
    );
    if (minutes != null) ctrl.startFocus(minutes);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(reminderControllerProvider.notifier);
    final focus = state.focusUntil;
    final snooze = state.snoozedUntil;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: Icon(focus != null ? Icons.do_not_disturb_on : Icons.do_not_disturb_on_outlined),
            title: Text(focus != null ? 'Mode Fokus aktif hingga ${_hhmm(focus)}' : 'Mode Fokus'),
            subtitle: Text(focus != null
                ? 'Semua pengingat ditahan.'
                : 'Tahan semua pengingat selama ${CvConstants.focusOptionsMin.join('/')} menit.'),
            trailing: focus != null
                ? TextButton(onPressed: ctrl.endFocus, child: const Text('Akhiri'))
                : TextButton(
                    onPressed: () => _pickDuration(context, ctrl), child: const Text('Mulai')),
          ),
          if (snooze != null)
            ListTile(
              leading: const Icon(Icons.snooze),
              title: Text('Pengingat ditunda hingga ${_hhmm(snooze)}'),
            ),
        ],
      ),
    );
  }
}

/// Pratinjau kamera kecil di Dashboard (Windows: frame yang baru dianalisis).
class _CameraPreviewCard extends ConsumerWidget {
  const _CameraPreviewCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final camera = ref.watch(cameraSourceProvider);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            key: const Key('dashboard-camera-preview'),
            borderRadius: BorderRadius.circular(12),
            child: CameraPreviewView(
              camera: camera,
              placeholder: ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: const Center(child: Icon(Icons.videocam_outlined, size: 40)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opsi demo/debug, hanya tampil dengan DummyFaceAnalyzer (test / VG_SIMULATION).
class _DemoCard extends StatelessWidget {
  const _DemoCard({required this.state, required this.ctrl});
  final MonitoringState state;
  final MonitoringController ctrl;

  @override
  Widget build(BuildContext context) {
    final ai = state.mode == MonitoringMode.ai;
    return Card(
      child: Column(
        children: [
          ListTile(
            dense: true,
            leading: const Icon(Icons.science_outlined),
            title: const Text('Opsi demo (analyzer simulasi)'),
            subtitle: const Text('Tidak tersedia saat memakai MediaPipe.'),
          ),
          if (ai) ...[
            SwitchListTile(
              title: const Text('Simulasi mata lelah (demo)'),
              subtitle: const Text('Kedipan jarang & mata sering tertutup lama'),
              value: state.simulatingFatigue,
              onChanged: ctrl.setFatigueSimulation,
            ),
            SwitchListTile(
              title: const Text('Simulasi terlalu dekat (demo)'),
              subtitle: Text('Wajah tiruan ±${(CvConstants.demoTooCloseDistanceMm / 10).round()} cm '
                  'dari layar → pengingat jarak'),
              value: state.simulatingTooClose,
              onChanged: ctrl.setTooCloseSimulation,
            ),
          ],
          SwitchListTile(
            title: const Text('Percepat 20-20-20 (debug)'),
            subtitle: Text('Interval menjadi ${CvConstants.debugRule202020Min} menit'),
            value: state.fast202020,
            onChanged: ctrl.setFast202020,
          ),
        ],
      ),
    );
  }
}
