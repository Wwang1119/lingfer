import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/paper_indexer.dart';
import '../domain/paper_index.dart';

part 'paper_guide_cards.dart';

enum PaperTab { clues, sections, figures }

/// Ephemeral state belongs to a single mounted reader, never a global provider.
class PaperVisit {
  PaperIndex? index;
  PaperTab tab = PaperTab.clues;
  Set<int>? sections;
  final offsets = <PaperTab, double>{};

  void clear() {
    index = null;
    tab = PaperTab.clues;
    sections = null;
    offsets.clear();
  }
}

class PaperGuideSheet extends StatefulWidget {
  const PaperGuideSheet({
    required this.book,
    required this.repository,
    required this.visit,
    this.pageCount,
    super.key,
  });
  final Book book;
  final PaperIndexer repository;
  final PaperVisit visit;
  final Future<int?> Function()? pageCount;

  @override
  State<PaperGuideSheet> createState() => _PaperGuideSheetState();
}

class _PaperGuideSheetState extends State<PaperGuideSheet> {
  PaperVisit get visit => widget.visit;
  final _scroll = ScrollController(keepScrollOffset: false);
  double? _progress;
  bool _opening = false;
  bool _showGaps = false;
  String? _problem;
  int _serial = 0;

  @override
  void initState() {
    super.initState();
    if (visit.index?.edition.matches(widget.book) == true) {
      _restoreScroll();
    } else {
      unawaited(_scan());
    }
    _scroll.addListener(_saveScroll);
  }

  @override
  void dispose() {
    _serial++;
    _scroll.dispose();
    super.dispose();
  }

  void _saveScroll() {
    if (_scroll.hasClients) visit.offsets[visit.tab] = _scroll.offset;
  }

  void _restoreScroll() {
    final value = visit.offsets[visit.tab] ?? 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(value.clamp(0.0, _scroll.position.maxScrollExtent));
      }
    });
  }

  void _tab(PaperTab value) {
    if (value == visit.tab) return;
    _saveScroll();
    setState(() => visit.tab = value);
    _restoreScroll();
  }

  Future<void> _scan() async {
    final serial = ++_serial;
    visit.clear();
    _problem = null;
    _progress = null;
    bool stale() => !mounted || serial != _serial;
    try {
      final pages = await widget.pageCount?.call();
      if (stale()) return;
      final result = await widget.repository.scan(
        widget.book,
        physicalPages: pages,
        cancelled: stale,
        onProgress: (n, total) {
          if (!stale()) setState(() => _progress = n / total);
        },
      );
      if (!stale()) setState(() => visit.index = result);
    } on PaperScanCancelled {
      return;
    } catch (e) {
      if (!stale()) {
        setState(
          () => _problem = e is PaperChanged
              ? '文档已变更，请回书架重新打开。'
              : '暂时无法识别文档结构。原书和阅读位置已保留。',
        );
      }
    }
  }

  Future<void> _open(PaperSourceLine line) async {
    if (_opening || visit.index == null) return;
    _saveScroll();
    setState(() => _opening = true);
    try {
      await widget.repository.resolve(visit.index!, line);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, line);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _problem = e is PaperChanged
            ? '这条线索与当前原文不再一致。请重新识别后查看。'
            : '读取原文失败，当前位置没有改变。';
        visit.clear();
      });
    }
  }

  void _toggleGaps() => setState(() => _showGaps = !_showGaps);

  void _select(Set<int>? selected) {
    setState(() {
      visit.sections =
          selected == null || selected.length == visit.index!.sections.length
          ? null
          : selected;
      visit.offsets.remove(PaperTab.clues);
      visit.offsets.remove(PaperTab.figures);
    });
  }

  void _close({bool clear = false}) {
    final nav = Navigator.of(context);
    if (clear) visit.clear();
    _serial++;
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = LingferAppTheme.paletteOf(context);
    final index = visit.index;
    return LingferBottomSheetShell(
      title: '论文导读',
      maxHeightFactor: .94,
      trailing: _opening
          ? const CupertinoActivityIndicator()
          : IconButton(
              tooltip: '关闭导读',
              onPressed: _close,
              icon: Icon(
                CupertinoIcons.xmark_circle_fill,
                color: colors.inkSecondary,
              ),
            ),
      child: Material(
        type: MaterialType.transparency,
        child: index == null ? _status(colors) : _guide(index, colors),
      ),
    );
  }

  Widget _status(LingferPalette colors) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem == null) ...[
          LinearProgressIndicator(value: _progress, color: colors.brand),
          const SizedBox(height: 14),
          Text('正在本机识别章节和页码，不会上传文档。', style: _info(colors)),
          const SizedBox(height: 12),
          LingferSecondaryButton(label: '取消识别', onPressed: _close),
        ] else ...[
          Text(_problem!, style: _info(colors)),
          const SizedBox(height: 14),
          LingferPrimaryButton(
            label: '重新识别',
            onPressed: () {
              setState(() => _problem = null);
              unawaited(_scan());
            },
          ),
        ],
      ],
    ),
  );

  Widget _guide(PaperIndex index, LingferPalette colors) {
    final selection = index.select(visit.sections);
    final figures = <PaperSourceLine>[
      for (final s in selection.sections) ...s.captions,
    ];
    final mode = visit.tab;
    final count = switch (mode) {
      PaperTab.clues => index.hasText ? PaperTopic.values.length + 1 : 0,
      PaperTab.sections => index.sections.length,
      PaperTab.figures => figures.isEmpty ? 1 : figures.length,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (index.hasText) ...[
          LingferEditorialSegmentedBar<PaperTab>(
            value: mode,
            items: const [
              EditorialSegmentItem(value: PaperTab.clues, label: '线索'),
              EditorialSegmentItem(value: PaperTab.sections, label: '章节'),
              EditorialSegmentItem(value: PaperTab.figures, label: '图表'),
            ],
            height: 46,
            onChanged: _tab,
          ),
          const SizedBox(height: 8),
        ],
        Flexible(
          child: ListView.builder(
            key: ValueKey(mode),
            controller: _scroll,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: count + 2,
            itemBuilder: (context, i) {
              if (i == 0) return _header(index, selection, colors);
              if (i == count + 1) return _footer(colors);
              final row = i - 1;
              return switch (mode) {
                PaperTab.sections => _chapter(
                  index,
                  index.sections[row],
                  colors,
                ),
                PaperTab.figures =>
                  figures.isEmpty
                      ? Text('在所选章节中没有识别到图表标题。', style: _info(colors))
                      : _source(
                          figures[row],
                          colors,
                          title: '图表标题',
                          key: 'figure_$row',
                        ),
                PaperTab.clues =>
                  row == PaperTopic.values.length
                      ? _recommended(selection, colors)
                      : _clue(PaperTopic.values[row], selection, colors),
              };
            },
          ),
        ),
      ],
    );
  }

  Widget _footer(LingferPalette colors) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('导读只在本次阅读期间保留。关闭书籍后自动清除。', style: _info(colors)),
        const SizedBox(height: 12),
        LingferSecondaryButton(
          label: '清除导读并关闭',
          onPressed: () => _close(clear: true),
        ),
      ],
    ),
  );
}
