import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/attempt.dart';
import '../api/generated/overstock_api.dart' as api;
import '../api/problem.dart';
import '../format.dart';
import '../home_bar.dart';
import '../loading.dart';
import '../session/session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'counts.dart';

class CountsPage extends ConsumerStatefulWidget {
  const CountsPage({super.key});

  @override
  ConsumerState<CountsPage> createState() => _CountsPageState();
}

class _CountsPageState extends ConsumerState<CountsPage> {
  late final _lifecycle = AppLifecycleListener(onResume: _refresh);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(stockSettingsProvider)
      ..invalidate(countsProvider);
    try {
      await ref.read(countsProvider.future);
    } catch (_) {
      // The page shows the error.
    }
  }

  Future<void> _start() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      builder: (_) => const _StartSheet(),
    );
    if (id == null || !mounted) return;
    ref.invalidate(countsProvider);
    await context.push('/contagens/$id');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(stockSettingsProvider);
    final counts = ref.watch(countsProvider);
    final open = counts.value?.items.where(isOpen).firstOrNull;
    final past = counts.value?.items.where((count) => !isOpen(count)).toList();
    final volatile = settings.value?.stockMode == api.StockMode.volatile;
    final error = settings.error ?? counts.error;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: homeAppBar(),
      bottomNavigationBar: const HomeBar(HomeTab.counts),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            children: [
              Semantics(header: true, child: Text('Contagens', style: text.headlineMedium)),
              const SizedBox(height: 8),
              Text(
                'Passe por cada lugar do armazém e informe o que encontrou. O sistema corrige o que '
                'mudou de lugar.',
                style: TextStyle(color: context.colors.mutedForeground),
              ),
              const SizedBox(height: 16),
              if (error != null)
                LoadError(message: errorMessage(error), onRetry: _refresh)
              else if (!settings.hasValue || !counts.hasValue)
                const SkeletonCards(),
              if (settings.hasValue && counts.hasValue) ...[
                if (settings.value!.schedule case final schedule?) ...[
                  _Schedule(schedule),
                  const SizedBox(height: 16),
                ],
                if (open != null)
                  _OpenCount(open)
                else if (volatile)
                  FilledButton(onPressed: _start, child: const Text('Iniciar contagem'))
                else
                  const Notice(
                    child: Text(
                      'As contagens são para o estoque volátil, e o armazém está no modo fixo.',
                    ),
                  ),
                if (past!.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child: Text('Contagens anteriores', style: text.titleMedium),
                  ),
                  const SizedBox(height: 12),
                  for (final count in past) _PastCount(count),
                ],
                if (counts.value!.next != null)
                  LoadMore(
                    key: ObjectKey(counts.value!.items),
                    load: ref.read(countsProvider.notifier).loadMore,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule(this.schedule);

  final api.CountSchedule schedule;

  @override
  Widget build(BuildContext context) {
    // It is a day, such as 2027-01-13, so it has no time zone.
    final due = schedule.dueDate.split('-').reversed.join('/');
    final late = schedule.status == api.CountScheduleStatus.overdue;
    final label = late
        ? 'Contagem atrasada: venceu em $due'
        : schedule.status == api.CountScheduleStatus.dueToday
        ? 'Hoje é dia de contagem'
        : 'Próxima contagem: $due';
    return Align(
      alignment: Alignment.centerLeft,
      child: StatusBadge(
        tone: schedule.status == api.CountScheduleStatus.upcoming ? Tone.info : Tone.notice,
        icon: late ? Icons.warning_amber : Icons.event_outlined,
        label: label,
      ),
    );
  }
}

class _OpenCount extends StatelessWidget {
  const _OpenCount(this.count);

  final api.Count count;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Contagem em andamento', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '${countKind(count)}. Iniciada em ${formatDateTime(count.startedAt)} por ${count.startedBy}.',
          style: TextStyle(color: context.colors.mutedForeground),
        ),
        const SizedBox(height: 14),
        CountProgress(count),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.push('/contagens/${count.id}'),
          child: const Text('Continuar a contagem'),
        ),
      ],
    ),
  );
}

class _PastCount extends StatelessWidget {
  const _PastCount(this.count);

  final api.Count count;

  @override
  Widget build(BuildContext context) {
    final completed = count.status == api.CountStatus.completed;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            StatusBadge(
              tone: completed ? Tone.success : Tone.neutral,
              icon: completed ? Icons.check_circle_outline : Icons.block,
              label: completed ? 'Concluída' : 'Cancelada',
            ),
            Text(
              '${countKind(count)}, iniciada em ${formatDateTime(count.startedAt)}. '
              '${formatNumber(count.visitedLocations)} de ${formatNumber(count.totalLocations)} '
              'lugares visitados.',
            ),
          ],
        ),
      ),
    );
  }
}

String countKind(api.Count count) =>
    count.withQuantities ? 'Completa, com quantidades' : 'De rotina';

class CountProgress extends StatelessWidget {
  const CountProgress(this.count, {super.key});

  final api.Count count;

  @override
  Widget build(BuildContext context) {
    final api.Count(visitedLocations: visited, totalLocations: total) = count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          '${formatNumber(visited)} de ${formatNumber(total)} lugares visitados',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : visited / total,
            minHeight: 10,
            borderRadius: BorderRadius.circular(5),
            color: context.colors.button,
            backgroundColor: context.colors.primarySoft,
          ),
        ),
      ],
    );
  }
}

/// Gives the ID of the count that was started, or of the one that was already open.
class _StartSheet extends ConsumerStatefulWidget {
  const _StartSheet();

  @override
  ConsumerState<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends ConsumerState<_StartSheet> {
  final _attempt = Attempt();
  bool _withQuantities = false;
  bool _sending = false;
  Object? _error;

  Future<void> _submit() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final count = await _attempt.send(
        'start $_withQuantities',
        (key) => ref
            .read(apiProvider)
            .counts
            .startCount(
              idempotencyKey: key,
              body: api.CountStart(withQuantities: _withQuantities),
            ),
      );
      if (mounted) Navigator.pop(context, count.id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = Problem.of(_error)?.countId;
    return PopScope(
      canPop: !_sending,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('Iniciar contagem', style: Theme.of(context).textTheme.titleLarge),
              ),
              const SizedBox(height: 6),
              const Text(
                'Ela passa por todos os lugares do armazém. Várias pessoas podem contar ao mesmo '
                'tempo, no aplicativo e na web.',
              ),
              const SizedBox(height: 12),
              RadioGroup<bool>(
                groupValue: _withQuantities,
                onChanged: (value) => setState(() => _withQuantities = value!),
                child: const Column(
                  children: [
                    RadioListTile(
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text('De rotina'),
                      subtitle: Text(
                        'Confere quais produtos estão em cada lugar. A quantidade é opcional.',
                      ),
                    ),
                    RadioListTile(
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text('Completa, com quantidades'),
                      subtitle: Text(
                        'Pede a quantidade de cada produto. É necessária para mudar para o modo fixo.',
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[const SizedBox(height: 12), ErrorText(errorMessage(_error!))],
              const SizedBox(height: 20),
              if (open != null)
                FilledButton(
                  onPressed: () => Navigator.pop(context, open),
                  child: const Text('Abrir a contagem em andamento'),
                )
              else
                FilledButton(
                  onPressed: _submit,
                  child: Text(_sending ? 'Iniciando…' : 'Iniciar contagem'),
                ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Voltar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
