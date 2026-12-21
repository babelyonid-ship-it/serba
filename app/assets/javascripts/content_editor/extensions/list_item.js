import ListItem from '@tiptap/extension-list-item';

export default ListItem.extend({
  draggable: true,

  // Tiptap defaults to `paragraph block*`, but CommonMark lets any block open a
  // list item, and the parser drops what the default will not accept.
  content: 'block+',

  addOptions() {
    return {
      ...this.parent?.(),
      HTMLAttributes: {
        dir: 'auto',
      },
    };
  },
});
