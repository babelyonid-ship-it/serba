function horizontalRule(state, node, ...position) {
  const [parent, index] = position;
  // `- ---` or `* ***` would read as a rule that ends the list
  const opensListItem = index === 0 && parent?.type.name === 'listItem';

  state.write(opensListItem ? '___' : node.attrs.markup || '---');
  state.closeBlock(node);
}

export default horizontalRule;
