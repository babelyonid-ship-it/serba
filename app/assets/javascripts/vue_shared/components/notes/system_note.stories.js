import { pinia } from '~/pinia/instance';
import SystemNote from './system_note.vue';

const stylesheetsRequireCtx = require.context(
  '../../../../stylesheets',
  true,
  /(page_bundles\/notes_shared)\.scss$/,
);

stylesheetsRequireCtx('./page_bundles/notes_shared.scss');

const commitList = (count) =>
  `<ul>${Array.from(
    { length: count },
    (_, i) => `<li><code>abc12${i}</code> - Commit number ${i + 1}</li>`,
  ).join('')}</ul>`;

const createNote = (noteHtml) => ({
  id: '1',
  author: { id: 1, name: 'Administrator', username: 'root', path: '/root', avatar_url: '' },
  note_html: noteHtml,
  system_note_icon_name: 'commit',
  created_at: '2026-12-01T00:00:00Z',
});

export default {
  component: SystemNote,
  title: 'vue_shared/components/notes/system_note',
};

const Template = (args) => ({
  pinia,
  components: { SystemNote },
  provide: { glFeatures: {} },
  props: Object.keys(args),
  template: `
    <ul class="notes main-notes-list timeline">
      <system-note :note="note" />
    </ul>`,
});

export const Default = Template.bind({});
Default.args = {
  note: createNote('<p dir="auto">changed the description</p>'),
};

export const WithCommitList = Template.bind({});
WithCommitList.args = {
  note: createNote(`<p dir="auto">added 5 commits</p>${commitList(5)}`),
};
