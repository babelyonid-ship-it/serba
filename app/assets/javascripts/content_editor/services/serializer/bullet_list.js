const RULE_MARKERS = ['-', '*'];
const plusBulletLists = new WeakMap();

const markerOf = (list) => list.attrs.bullet || '*';

const writesNothing = (block) =>
  !block ||
  (block.type.name === 'paragraph' &&
    block.content.content.every((inline) => inline.type.name === 'hardBreak'));

// The innermost list of a line that would hold only three or more identical `-` or `*` markers
const innermostOfRuleLine = (list, item) => {
  const lists = [list];
  let block = item.firstChild;

  while (block?.type.name === 'bulletList') {
    lists.push(block);
    block = block.firstChild?.firstChild;
  }

  const marker = markerOf(list);
  const isRule =
    lists.length >= 3 &&
    RULE_MARKERS.includes(marker) &&
    lists.every((nested) => markerOf(nested) === marker) &&
    writesNothing(block);

  return isRule ? lists.at(-1) : null;
};

function bulletList(state, node) {
  const plusLists = plusBulletLists.get(state) ?? new WeakSet();

  plusBulletLists.set(state, plusLists);
  // Each list checks the run that starts at itself, so every run of markers is covered
  node.forEach((item) => {
    const innermost = innermostOfRuleLine(node, item);
    if (innermost) plusLists.add(innermost);
  });

  const bullet = plusLists.has(node) ? '+' : markerOf(node);

  state.renderList(node, '  ', () => `${bullet} `);
}

export default bulletList;
