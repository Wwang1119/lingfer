import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/notebook_providers.dart';
import '../data/review_schedule.dart';
import '../data/vocab_service.dart';
import '../domain/vocab_notebook.dart';
import 'notebook_header.dart';
import 'vocab_list_widgets.dart';
import 'vocab_source_picker_sheet.dart';

class VocabScreen extends ConsumerWidget {
  const VocabScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _NotebookView(key: ObjectKey(ref.watch(vocabDaoProvider)));
}

class _NotebookView extends ConsumerStatefulWidget {
  const _NotebookView({super.key});
  @override
  ConsumerState<_NotebookView> createState() => _NotebookState();
}

class _NotebookState extends ConsumerState<_NotebookView> {
  final _input = TextEditingController();
  Timer? _pending;
  bool _searching = false;
  String _query = '';
  String? _source;
  String _status = VocabStatus.learning;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(vocabServiceProvider)
          .repairEmptySentences()
          .catchError((Object _) => 0);
    });
  }

  @override
  void dispose() {
    _pending?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
    setState(change);
  }

  void _toggleSearch() {
    _pending?.cancel();
    FocusScope.of(context).unfocus();
    _input.clear();
    _update(() {
      _searching = !_searching;
      _query = '';
    });
  }

  void _changeQuery(String raw) {
    _pending?.cancel();
    final query = foldNotebookQuery(raw);
    if (query.isEmpty || query == _query) {
      _update(() => _query = query);
    } else {
      _pending = Timer(const Duration(milliseconds: 140), () {
        if (mounted) _update(() => _query = query);
      });
      setState(() {});
    }
  }

  void _clearFilters() {
    _pending?.cancel();
    _input.clear();
    _update(() {
      _source = null;
      _query = '';
    });
  }

  void _retry() {
    ref.invalidate(notebookProvider);
    ref.invalidate(dueReviewCountStreamProvider);
    if (_query.isNotEmpty) ref.invalidate(notebookMatchesProvider(_query));
  }

  Future<void> _reviewSource(
    List<VocabSourceBucket> reviewable,
    String? selected,
  ) async {
    if (_picking || reviewable.isEmpty) return;
    _picking = true;
    try {
      final target = selected != null
          ? reviewable.where((b) => b.sourceKey == selected).firstOrNull
          : await LingferBottomSheetShell.show<VocabSourceBucket>(
              context: context,
              useRootNavigator: true,
              builder: (_) => VocabSourcePickerSheet(buckets: reviewable),
            );
      if (!mounted ||
          target == null ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final latest = ref
          .read(notebookSourcesProvider)
          .where((b) => b.sourceKey == target.sourceKey && b.learningCount > 0)
          .firstOrNull;
      if (latest != null) {
        await context.push<void>(
          LingferRoutes.reviewPath(
            sourceKey: latest.sourceKey,
            sourceTitle: latest.title,
          ),
        );
      }
    } finally {
      _picking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final index = ref.watch(notebookProvider);
    final data = index.asData?.value;
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _searching) _toggleSearch();
      },
      child: Scaffold(
        backgroundColor: palette.background,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: LingferTokens.tabletPageMaxWidth,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: LingferTokens.pageHorizontalPadding(context),
                ),
                child: CustomScrollView(
                  primary: true,
                  key: const PageStorageKey<String>('vocab_scroll'),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    if (index.hasError)
                      _error()
                    else if (data == null)
                      _loading()
                    else
                      ..._contents(data),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: LingferTokens.floatingNavClearance(context),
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

  List<Widget> _contents(VocabNotebook data) {
    final schedule = ref.watch(dueReviewCountStreamProvider);
    final buckets = ref.watch(notebookSourcesProvider);
    final selected = buckets.any((b) => b.sourceKey == _source)
        ? _source
        : null;
    final reviewable = buckets
        .where(
          (b) =>
              b.learningCount > 0 &&
              (selected == null || b.sourceKey == selected),
        )
        .toList();
    final waiting = _pending?.isActive == true;
    final search = waiting || _query.isEmpty
        ? null
        : ref.watch(notebookMatchesProvider(_query));
    final mastered = _status == VocabStatus.mastered;
    final results = waiting
        ? const NotebookResults([], [])
        : data.results(
            mastered: mastered,
            source: selected,
            query: _query,
            hits: search?.asData?.value,
          );
    return [
      SliverLayoutBuilder(
        builder: (context, bounds) => SliverToBoxAdapter(
          child: NotebookHeader(
            compact:
                _searching &&
                bounds.viewportMainAxisExtent <
                    MediaQuery.sizeOf(context).height - 98,
            short: bounds.viewportMainAxisExtent < 230,
            data: data,
            dueCount: schedule.asData?.value,
            status: _status,
            onStatus: (value) => _update(() => _status = value),
            buckets: buckets,
            selected: selected,
            onSource: (value) => _update(() => _source = value),
            onStart: () => context.push(LingferRoutes.review),
            onReviewSource: reviewable.isEmpty
                ? null
                : () => _reviewSource(reviewable, selected),
            search: _searching ? _input : null,
            onQuery: _changeQuery,
            onToggleSearch: _toggleSearch,
            count: search?.hasValue == true ? results.count : null,
          ),
        ),
      ),
      if (!_searching && schedule.hasError) _error(),
      if (search?.hasError == true)
        _error()
      else if (waiting || search?.isLoading == true)
        _loading()
      else if (results.count == 0)
        SliverToBoxAdapter(
          child: _query.isNotEmpty || selected != null
              ? _noMatches()
              : EmptyVocabPlaceholderCard(isMasteredTab: mastered),
        )
      else
        GroupedVocabList(results: results, groupDates: _query.isEmpty),
    ];
  }

  Widget _loading() => const SliverToBoxAdapter(
    child: Center(child: CupertinoActivityIndicator()),
  );
  Widget _error() => SliverToBoxAdapter(
    child: Column(
      children: [
        const Text(LingferStrings.vocabLoadFailed),
        CupertinoButton(
          onPressed: _retry,
          child: const Text(LingferStrings.retry),
        ),
      ],
    ),
  );
  Widget _noMatches() => LingferSurfaceCard(
    child: Column(
      children: [
        Text(
          _query.isNotEmpty
              ? LingferVocabStrings.noMatches
              : LingferVocabStrings.sourceEmpty,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSecondaryButton(
          label: LingferVocabStrings.clearFilters,
          onPressed: _clearFilters,
        ),
      ],
    ),
  );
}
