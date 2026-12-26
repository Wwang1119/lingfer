part of 'paper_guide_sheet.dart';

TextStyle _info(LingferPalette p) =>
    TextStyle(fontSize: 14, height: 1.48, color: p.inkSecondary);
TextStyle _heading(LingferPalette p) => TextStyle(
  fontSize: 16,
  height: 1.35,
  fontWeight: FontWeight.w600,
  color: p.ink,
);

extension _PaperCards on _PaperGuideSheetState {
  Widget _scopeChip(
    LingferPalette p,
    String label,
    bool selected,
    Set<int>? next, {
    Key? key,
  }) => ChoiceChip(
    key: key,
    label: Text(label),
    labelStyle: _info(p).copyWith(
      color: selected ? p.onBrand : p.ink,
      fontWeight: FontWeight.w600,
    ),
    selected: selected,
    backgroundColor: p.surface,
    selectedColor: p.brand,
    checkmarkColor: p.onBrand,
    shape: const StadiumBorder(),
    side: BorderSide(color: selected ? p.brand : p.divider),
    onSelected: (_) => _select(next),
  );

  Widget _header(PaperIndex index, PaperSelection view, LingferPalette p) {
    final n = index.physicalPages;
    final missing = index.missingPageLabel;
    final unnumbered = index.hasUnmappedText || n == null;
    final summary = !index.hasText
        ? '没有可解析的正文'
        : unnumbered
        ? '${index.sections.length} 节 · ${index.select().paragraphs} 段'
        : '共 $n 页 · ${index.mappedPages.length} 页有文字';
    final selected = visit.sections;
    final abstracts = index.abstracts;
    final all = selected == null;
    final abstractOnly =
        !all &&
        selected.length == abstracts.length &&
        selected.containsAll(abstracts);
    final scope = all
        ? '全部可读内容'
        : abstractOnly
        ? '仅摘要'
        : '已选 ${view.sections.length} 节';

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visit.tab == PaperTab.clues) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 5,
              children: [
                Text(summary, style: _heading(p)),
                Text('本机识别', style: _info(p).copyWith(color: p.brand)),
              ],
            ),
            const SizedBox(height: 6),
            if (!index.hasText)
              Text('可以继续看原版。需要查词时，可在原页框选区域进行本机识字。', style: _info(p))
            else if (unnumbered)
              Text(
                index.hasUnmappedText
                    ? '部分段落没有可靠页码，按章节定位。'
                    : '未核实总页数，无法判断所有缺页。',
                style: _info(p),
              ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '第 $missing 页没有可用正文。',
                style: _info(p),
                maxLines: _showGaps ? null : 2,
                overflow: _showGaps
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
              ),
              if (missing.length > 18)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _toggleGaps,
                    child: Text(_showGaps ? '收起页码' : '查看全部页码'),
                  ),
                ),
            ],
            if (index.hasText) ...[
              Text(
                '双栏、图表${index.hasFormula ? '和公式' : ''}请核对原版。原文不上传。',
                style: _info(p),
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (index.hasText) ...[
            if (visit.tab == PaperTab.sections) ...[
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _scopeChip(p, '全部', all, null),
                  if (abstracts.isNotEmpty &&
                      abstracts.length != index.sections.length)
                    _scopeChip(
                      p,
                      '只看摘要',
                      abstractOnly,
                      abstracts.toSet(),
                      key: const Key('paper_abstract'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('勾选范围后查看线索和图表，点章节标题回到原文。', style: _info(p)),
            ] else
              Semantics(
                button: true,
                child: InkWell(
                  key: const Key('paper_scope'),
                  onTap: () => _tab(PaperTab.sections),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$scope · ${view.paragraphs} 段',
                            style: _info(p).copyWith(
                              color: p.brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('选章节', style: _info(p).copyWith(color: p.brand)),
                        Icon(
                          CupertinoIcons.chevron_right,
                          color: p.brand,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _clue(PaperTopic topic, PaperSelection view, LingferPalette p) {
    final line = view.hints[topic];
    if (line != null) {
      return _source(line, p, title: topic.label, key: topic.name);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 0, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(topic.label, style: _heading(p)),
          const SizedBox(height: 4),
          Text(
            visit.sections == null ? '未识别到对应原句。' : '所选章节没有匹配的原句。',
            style: _info(p),
          ),
        ],
      ),
    );
  }

  Widget _source(
    PaperSourceLine line,
    LingferPalette p, {
    required String title,
    required String key,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        button: true,
        child: LingferSurfaceCard(
          key: Key('paper_source_$key'),
          onTap: () => _open(line),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _heading(p)),
              const SizedBox(height: 8),
              Text(
                line.text,
                style: TextStyle(
                  color: p.ink,
                  fontFamily: LingferTokens.bodySerifFamily,
                  fontSize: 17,
                  height: 1.52,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      line.anchor.label,
                      style: _info(p).copyWith(color: p.brand),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    CupertinoIcons.arrow_up_right,
                    color: p.brand,
                    size: 17,
                    semanticLabel: '查看原文',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chapter(PaperIndex index, PaperSection section, LingferPalette p) {
    final selected = visit.sections;
    final enabled = selected == null || selected.contains(section.index);
    final only = enabled && (selected?.length ?? index.sections.length) == 1;
    final anchor = section.first.anchor;
    final origin = anchor.page == null
        ? '第 ${anchor.chapter + 1} 章'
        : '第 ${anchor.page! + 1} 页';
    return Row(
      children: [
        Checkbox.adaptive(
          key: Key('paper_section_${section.index}'),
          value: enabled,
          semanticLabel: '将${section.title}包含在导读中',
          onChanged: only
              ? null
              : (v) {
                  final next = selected == null
                      ? {for (final s in index.sections) s.index}
                      : {...selected};
                  if (v == true) {
                    next.add(section.index);
                  } else {
                    next.remove(section.index);
                  }
                  _select(next);
                },
        ),
        Expanded(
          child: ListTile(
            contentPadding: EdgeInsets.only(left: (section.level - 1) * 9.0),
            title: Text(section.title, style: _heading(p)),
            subtitle: Text(
              '$origin · 共 ${section.paragraphs} 段',
              style: _info(p),
            ),
            trailing: Icon(
              CupertinoIcons.arrow_up_right,
              size: 16,
              color: p.brand,
            ),
            onTap: () => _open(section.first),
          ),
        ),
      ],
    );
  }

  Widget _recommended(PaperSelection view, LingferPalette p) {
    final items = view.recommended;
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('十分钟精读', style: _heading(p)),
        const SizedBox(height: 4),
        Text('时间有限时，可以先读这 ${items.length} 段。', style: _info(p)),
        for (final item in items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              view.hints.entries.firstWhere((e) => e.value == item).key.label,
              style: _heading(p),
            ),
            subtitle: Text(item.anchor.label, style: _info(p)),
            trailing: Icon(
              CupertinoIcons.arrow_up_right,
              color: p.brand,
              size: 18,
            ),
            onTap: () => _open(item),
          ),
      ],
    );
  }
}
