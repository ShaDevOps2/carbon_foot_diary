import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../data/app_state.dart';
import '../../domain/models.dart';

/// Goals management list loaded via [FutureBuilder] with full CRUD
/// (Create, Read, Update, Delete) backed by SQLite (FR-10).
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  Future<List<Goal>>? _goalsFuture;
  int _lastDataVersion = -1;
  String? _lastUserId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (_goalsFuture == null ||
        _lastDataVersion != s.dataVersion ||
        _lastUserId != s.currentUser?.id) {
      _lastDataVersion = s.dataVersion;
      _lastUserId = s.currentUser?.id;
      _goalsFuture = s.fetchMyGoals();
    }
  }

  void _reload() {
    setState(() {
      _goalsFuture = AppScope.read(context).fetchMyGoals();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emission Goals')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateGoalScreen()),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: FutureBuilder<List<Goal>>(
            future: _goalsFuture,
            builder: (context, snapshot) {
              // 1. LOADING STATE
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LoadingState(message: 'Loading your goals…');
              }

              // 2. ERROR STATE
              if (snapshot.hasError) {
                return ErrorState(
                  title: 'Could not load goals',
                  message: '${snapshot.error}',
                  onRetry: _reload,
                );
              }

              final goals = snapshot.data ?? [];

              // 3. EMPTY STATE
              if (goals.isEmpty) {
                return EmptyState(
                  icon: Icons.flag_outlined,
                  title: 'No goals set yet',
                  message: 'Set reduction targets to stay motivated and track improvements.',
                  action: 'Set your first goal',
                  onAction: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CreateGoalScreen()),
                  ),
                );
              }

              // 4. DATA STATE
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  itemCount: goals.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (_, i) => GoalCard(goal: goals[i], showActions: true),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, this.showActions = false});
  final Goal goal;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final actual = s.goalActual(goal);
    final status = s.goalStatus(goal);
    final progress = goal.target > 0 ? (actual / goal.target).clamp(0.0, 1.0) : 0.0;
    final t = Theme.of(context).textTheme;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(goal.name, style: t.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '${goal.period.name.toUpperCase()} · ${goal.category?.label ?? "All categories"}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              StatusPill(label: status.label, color: status.color, icon: status.icon),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Current: ${Fmt.kgShort(actual)} kg', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                'Target: ${Fmt.kgShort(goal.target)} kg',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SoftProgressBar(
            value: progress,
            color: status.color,
            height: 10,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.date_range_rounded, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                '${Fmt.dateShort(goal.start)} – ${Fmt.dateShort(goal.end)}',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
              ),
              const Spacer(),
              if (showActions) ...[
                IconButton(
                  tooltip: 'Edit goal',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CreateGoalScreen(existing: goal)),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete goal',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.coral),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Delete this goal?',
                      message: 'Are you sure you want to remove "${goal.name}"?',
                      confirm: 'Delete',
                      destructive: true,
                    );
                    if (ok && context.mounted) {
                      await s.deleteGoal(goal);
                      if (!context.mounted) return;
                      showSnack(context, 'Goal deleted');
                    }
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class CreateGoalScreen extends StatefulWidget {
  const CreateGoalScreen({super.key, this.existing});
  final Goal? existing;

  @override
  State<CreateGoalScreen> createState() => _CreateGoalScreenState();
}

class _CreateGoalScreenState extends State<CreateGoalScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _target;
  late GoalPeriod _period;
  CategoryType? _category;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _target = TextEditingController(text: e != null ? e.target.toString() : '');
    _period = e?.period ?? GoalPeriod.weekly;
    _category = e?.category;
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final s = AppScope.read(context);
      final today = widget.existing?.start ?? AppState.dayOf(DateTime.now());
      final DateTime end;
      switch (_period) {
        case GoalPeriod.daily:
          end = today;
          break;
        case GoalPeriod.weekly:
          end = today.add(const Duration(days: 6));
          break;
        case GoalPeriod.monthly:
          end = DateTime(today.year, today.month + 1, 0);
          break;
      }
      final targetVal = double.parse(_target.text);
      final goal = widget.existing != null
          ? (widget.existing!
            ..name = _name.text.trim()
            ..period = _period
            ..baseline = targetVal * 1.25
            ..target = targetVal
            ..start = today
            ..end = end
            ..category = _category)
          : Goal(
              id: 'g${DateTime.now().microsecondsSinceEpoch}',
              userId: s.currentUser!.id,
              name: _name.text.trim(),
              period: _period,
              baseline: targetVal * 1.25,
              target: targetVal,
              start: today,
              end: end,
              category: _category,
            );

      await s.saveGoal(goal);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, _isEditing ? 'Goal updated!' : 'Goal created!');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Failed to save goal: $e', icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit reduction goal' : 'Set reduction goal')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Goal name',
                    hintText: 'e.g. Keep commute under 20 kg',
                    prefixIcon: Icon(Icons.flag_rounded),
                  ),
                  validator: (v) => Validators.required(v, 'Goal name'),
                ),
                const SizedBox(height: 16),
                Text('Period', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<GoalPeriod>(
                  segments: const [
                    ButtonSegment(value: GoalPeriod.daily, label: Text('Daily')),
                    ButtonSegment(value: GoalPeriod.weekly, label: Text('Weekly')),
                    ButtonSegment(value: GoalPeriod.monthly, label: Text('Monthly')),
                  ],
                  selected: {_period},
                  onSelectionChanged: (s) => setState(() => _period = s.first),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _target,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Target maximum (kg CO₂e)',
                    hintText: 'e.g. 50',
                    prefixIcon: Icon(Icons.track_changes_rounded),
                  ),
                  validator: Validators.positiveNumber,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<CategoryType?>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    labelText: 'Category filter (optional)',
                    prefixIcon: Icon(Icons.category_rounded),
                  ),
                  borderRadius: BorderRadius.circular(16),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All categories (Overall footprint)')),
                    for (final c in CategoryType.values)
                      DropdownMenuItem(value: c, child: Text(c.label)),
                  ],
                  onChanged: (v) => setState(() => _category = v),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_isEditing ? 'Update Goal' : 'Save Goal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
