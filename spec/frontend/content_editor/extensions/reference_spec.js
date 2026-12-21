import Collaboration from '@tiptap/extension-collaboration';
import { builders } from 'prosemirror-test-builder';
import * as Y from 'yjs';
import waitForPromises from 'helpers/wait_for_promises';
import HardBreak from '~/content_editor/extensions/hard_break';
import Link from '~/content_editor/extensions/link';
import Reference from '~/content_editor/extensions/reference';
import ReferenceLabel from '~/content_editor/extensions/reference_label';
import AssetResolver from '~/content_editor/services/asset_resolver';
import {
  RESOLVED_ISSUE_HTML,
  RESOLVED_MERGE_REQUEST_HTML,
  RESOLVED_EPIC_HTML,
  RESOLVED_LABEL_HTML,
  RESOLVED_SNIPPET_HTML,
  RESOLVED_MILESTONE_HTML,
  RESOLVED_USER_HTML,
  RESOLVED_VULNERABILITY_HTML,
  RESOLVED_USER_WITH_DOTS_HTML,
  REPOSITORY_RELATIVE_LINK_HTML,
  REPOSITORY_RELATIVE_IMAGE_HTML,
  UPLOAD_IMAGE_HTML,
  LINK_REFERENCE_HTML,
} from '../test_constants';
import { createTestEditor, waitUntilTransaction } from '../test_utils';

// Every reference filter in lib/banzai/filter/references (CE and EE) plus the reference
// type of the personal snippet filter; each emits `class="gfm gfm-<type>"` together with
// `data-reference-type="<type>"`.
const BACKEND_REFERENCE_TYPES = [
  'alert',
  'commit',
  'commit_range',
  'design',
  'epic',
  'external_issue',
  'feature_flag',
  'issue',
  'iteration',
  'iterations_cadence',
  'merge_request',
  'milestone',
  'project',
  'snippet',
  'user',
  'vulnerability',
  'wiki_page',
  'work_item',
];

describe('content_editor/extensions/reference', () => {
  let tiptapEditor;
  let doc;
  let p;
  let reference;
  let referenceLabel;
  let renderMarkdown;
  let assetResolver;

  const createEditor = (extensions = []) => {
    renderMarkdown = jest.fn().mockImplementation(() => new Promise(() => {}));
    assetResolver = new AssetResolver({ renderMarkdown });

    tiptapEditor = createTestEditor({
      extensions: [Reference.configure({ assetResolver }), ReferenceLabel, ...extensions],
    });

    ({ doc, paragraph: p, reference, referenceLabel } = builders(tiptapEditor.schema));
  };

  const inputText = (text) => {
    const { view } = tiptapEditor;
    const { from, to } = view.state.selection;
    const handled = view.someProp('handleTextInput', (fn) => fn(view, from, to, text));
    if (!handled) view.dispatch(view.state.tr.insertText(text, from, to));
  };

  const typeText = (text) => {
    for (const char of text) inputText(char);
  };

  afterEach(() => tiptapEditor.destroy());

  describe('when typing a valid reference input rule', () => {
    beforeEach(() => createEditor([Link, HardBreak]));

    // eslint-disable-next-line max-params
    const buildExpectedDoc = (href, originalText, referenceType, text = originalText) =>
      doc(p(reference({ className: null, href, originalText, referenceType, text }), ' '));

    // eslint-disable-next-line max-params
    const buildExpectedDocForLabel = (href, originalText, text, color) =>
      doc(
        p(
          referenceLabel({
            className: null,
            referenceType: 'label',
            href,
            originalText,
            text,
            color,
          }),
          ' ',
        ),
      );

    it.each`
      inputRuleText          | mockReferenceHtml              | expectedDoc
      ${'#1'}                | ${RESOLVED_ISSUE_HTML}         | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/issues/1', '#1', 'issue', '#1 (closed)')}
      ${'#1+'}               | ${RESOLVED_ISSUE_HTML}         | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/issues/1', '#1+', 'issue', '500 error on MR approvers edit page (#1 - closed)')}
      ${'#1+s'}              | ${RESOLVED_ISSUE_HTML}         | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/issues/1', '#1+s', 'issue', '500 error on MR approvers edit page (#1 - closed) • Unassigned')}
      ${'!1'}                | ${RESOLVED_MERGE_REQUEST_HTML} | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/merge_requests/1', '!1', 'merge_request', '!1 (merged)')}
      ${'!1+'}               | ${RESOLVED_MERGE_REQUEST_HTML} | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/merge_requests/1', '!1+', 'merge_request', 'Enhance the LDAP group synchronization (!1 - merged)')}
      ${'!1+s'}              | ${RESOLVED_MERGE_REQUEST_HTML} | ${() => buildExpectedDoc('/gitlab-org/gitlab/-/merge_requests/1', '!1+s', 'merge_request', 'Enhance the LDAP group synchronization (!1 - merged) • John Doe')}
      ${'&1'}                | ${RESOLVED_EPIC_HTML}          | ${() => buildExpectedDoc('/groups/gitlab-org/-/epics/1', '&1', 'epic', '&1')}
      ${'&1+'}               | ${RESOLVED_EPIC_HTML}          | ${() => buildExpectedDoc('/groups/gitlab-org/-/epics/1', '&1+', 'epic', 'Approvals in merge request list (&1)')}
      ${'@root'}             | ${RESOLVED_USER_HTML}          | ${() => buildExpectedDoc('/root', '@root', 'user')}
      ${'~Aquanix'}          | ${RESOLVED_LABEL_HTML}         | ${() => buildExpectedDocForLabel('/gitlab-org/gitlab-shell/-/issues?label_name=Aquanix', '~Aquanix', 'Aquanix', 'rgb(230, 84, 49)')}
      ${'%v4.0'}             | ${RESOLVED_MILESTONE_HTML}     | ${() => buildExpectedDoc('/gitlab-org/gitlab-shell/-/milestones/5', '%v4.0', 'milestone')}
      ${'$25'}               | ${RESOLVED_SNIPPET_HTML}       | ${() => buildExpectedDoc('/gitlab-org/gitlab-shell/-/snippets/25', '$25', 'snippet')}
      ${'[vulnerability:1]'} | ${RESOLVED_VULNERABILITY_HTML} | ${() => buildExpectedDoc('/gitlab-org/gitlab-shell/-/security/vulnerabilities/1', '[vulnerability:1]', 'vulnerability')}
    `(
      'replaces the input rule ($inputRuleText) with a reference node',
      async ({ inputRuleText, mockReferenceHtml, expectedDoc }) => {
        renderMarkdown.mockResolvedValueOnce({ body: mockReferenceHtml });
        typeText(`${inputRuleText} `);
        await waitForPromises();

        expect(tiptapEditor.getJSON()).toEqual(expectedDoc().toJSON());
      },
    );

    it('resolves a reference and delimiter delivered in one text input event', async () => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_MERGE_REQUEST_HTML });
      inputText('!1 ');
      await waitForPromises();

      expect(tiptapEditor.state.doc).toEqual(
        buildExpectedDoc(
          '/gitlab-org/gitlab/-/merge_requests/1',
          '!1',
          'merge_request',
          '!1 (merged)',
        ),
      );
    });

    it.each(['', ','])('resolves a reference finished with "%s" and Enter', async (punctuation) => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_MERGE_REQUEST_HTML });

      typeText(`!1${punctuation}`);
      tiptapEditor.commands.keyboardShortcut('Enter');
      await waitForPromises();

      expect(tiptapEditor.state.doc).toEqual(
        doc(
          p(
            reference({
              href: '/gitlab-org/gitlab/-/merge_requests/1',
              originalText: '!1',
              referenceType: 'merge_request',
              text: '!1 (merged)',
            }),
            punctuation,
          ),
          p(),
        ),
      );
    });

    describe('when the reference is extended before it resolves', () => {
      beforeEach(async () => {
        renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_MERGE_REQUEST_HTML });

        typeText('!1');
        tiptapEditor.commands.keyboardShortcut('Enter');
        tiptapEditor.commands.insertContentAt(3, '0');
        await waitForPromises();
      });

      it('discards an Enter-triggered lookup', () => {
        expect(renderMarkdown).toHaveBeenCalled();
        expect(tiptapEditor.state.doc).toEqual(doc(p('!10'), p()));
      });
    });

    it('resolves a reference typed immediately after a hard break', async () => {
      const { hardBreak } = builders(tiptapEditor.schema);
      tiptapEditor.commands.setContent('<p>line<br></p>');
      tiptapEditor.commands.setTextSelection(tiptapEditor.state.doc.content.size - 1);
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_MERGE_REQUEST_HTML });

      typeText('!1 ');
      await waitForPromises();

      expect(tiptapEditor.state.doc).toEqual(
        doc(
          p(
            'line',
            hardBreak(),
            reference({
              href: '/gitlab-org/gitlab/-/merge_requests/1',
              originalText: '!1',
              referenceType: 'merge_request',
              text: '!1 (merged)',
            }),
            ' ',
          ),
        ),
      );
    });

    it('resolves references correctly around punctuation', async () => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_USER_HTML });
      typeText('@root, could you help?');
      await waitForPromises();

      expect(tiptapEditor.getJSON()).toEqual(
        doc(
          p(
            reference({
              referenceType: 'user',
              originalText: '@root',
              text: '@root',
              href: '/root',
            }),
            ', could you help?',
          ),
        ).toJSON(),
      );
    });

    it('resolves references correctly around parenthesis', async () => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_USER_HTML });
      typeText('Lets ask Administrator (@root) for help here');
      await waitForPromises();

      expect(tiptapEditor.getJSON()).toEqual(
        doc(
          p(
            'Lets ask Administrator (',
            reference({
              referenceType: 'user',
              originalText: '@root',
              text: '@root',
              href: '/root',
            }),
            ') for help here',
          ),
        ).toJSON(),
      );
    });

    it('correctly resolves references with dots in them', async () => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_USER_WITH_DOTS_HTML });
      typeText('Lets ask @root.with.dots for help here');
      await waitForPromises();

      expect(tiptapEditor.getJSON()).toEqual(
        doc(
          p(
            'Lets ask ',
            reference({
              referenceType: 'user',
              originalText: '@root.with.dots',
              text: '@root.with.dots',
              href: '/root.with.dots',
            }),
            ' for help here',
          ),
        ).toJSON(),
      );
    });

    it('resolves multiple references in the same paragraph correctly', async () => {
      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_ISSUE_HTML });
      typeText('#1+ ');
      await waitForPromises();

      renderMarkdown.mockResolvedValueOnce({ body: RESOLVED_MERGE_REQUEST_HTML });
      typeText('was resolved with !1+ ');
      await waitForPromises();

      expect(tiptapEditor.getJSON()).toEqual(
        doc(
          p(
            reference({
              referenceType: 'issue',
              originalText: '#1+',
              text: '500 error on MR approvers edit page (#1 - closed)',
              href: '/gitlab-org/gitlab/-/issues/1',
            }),
            ' was resolved with ',
            reference({
              referenceType: 'merge_request',
              originalText: '!1+',
              text: 'Enhance the LDAP group synchronization (!1 - merged)',
              href: '/gitlab-org/gitlab/-/merge_requests/1',
            }),
            ' ',
          ),
        ).toJSON(),
      );
    });

    const href = '/other/project/-/merge_requests/1';
    const setLinkedTitle = (title) => {
      tiptapEditor.commands.setContent(`<p><a href="${href}">${title}</a></p>`);
      tiptapEditor.commands.setTextSelection(tiptapEditor.state.doc.content.size - 1);
    };

    describe.each([
      ['MR (!1) · Merge requests', 'x'],
      ['MR !1', ' '],
    ])('when typing after the pasted link "%s"', (title, input) => {
      let linkedText;

      beforeEach(async () => {
        setLinkedTitle(title);
        linkedText = tiptapEditor.state.doc.firstChild.firstChild;
        renderMarkdown.mockResolvedValue({ body: RESOLVED_MERGE_REQUEST_HTML });

        typeText(input);
        await waitForPromises();
      });

      it('preserves the pasted link', () => {
        expect(tiptapEditor.state.doc).toEqual(doc(p(linkedText, input)));
        expect(renderMarkdown).not.toHaveBeenCalled();
      });
    });

    it('resolves only the newly typed occurrence of the same reference', async () => {
      setLinkedTitle('MR (!1) · Merge requests');
      const linkedText = tiptapEditor.state.doc.firstChild.firstChild;
      renderMarkdown.mockResolvedValue({ body: RESOLVED_MERGE_REQUEST_HTML });

      typeText(' !1 ');
      await waitForPromises();

      expect(tiptapEditor.state.doc).toEqual(
        doc(
          p(
            linkedText,
            ' ',
            reference({
              href: '/gitlab-org/gitlab/-/merge_requests/1',
              originalText: '!1',
              referenceType: 'merge_request',
              text: '!1 (merged)',
            }),
            ' ',
          ),
        ),
      );
    });

    describe('when the typed reference is deleted during lookup', () => {
      beforeEach(async () => {
        tiptapEditor.commands.setContent('<p>Earlier !1 here</p><p></p>');
        tiptapEditor.commands.setTextSelection(tiptapEditor.state.doc.content.size - 1);
        renderMarkdown.mockResolvedValue({ body: RESOLVED_MERGE_REQUEST_HTML });

        typeText('!1 ');
        tiptapEditor.commands.deleteRange({
          from: tiptapEditor.state.selection.from - 3,
          to: tiptapEditor.state.selection.from,
        });
        await waitForPromises();
      });

      it('leaves other occurrences alone', () => {
        expect(tiptapEditor.state.doc).toEqual(doc(p('Earlier !1 here'), p()));
      });
    });

    it('preserves a link applied to the reference while the lookup is pending', async () => {
      renderMarkdown.mockResolvedValue({ body: RESOLVED_MERGE_REQUEST_HTML });

      typeText('!1 ');
      tiptapEditor.chain().setTextSelection({ from: 1, to: 3 }).setLink({ href }).run();
      const linkedDoc = tiptapEditor.state.doc;
      await waitForPromises();

      expect(tiptapEditor.state.doc).toEqual(linkedDoc);
    });

    it('resolves the input rule lazily in the correct position if the user makes a change before the request resolves', async () => {
      let resolvePromise;
      const promise = new Promise((resolve) => {
        resolvePromise = (body) => resolve({ body });
      });

      renderMarkdown.mockImplementation(() => promise);

      typeText('#1+ ');

      // insert a new paragraph at a random location
      tiptapEditor.commands.insertContentAt(0, {
        type: 'paragraph',
        content: [{ type: 'text', text: 'Hello' }],
      });

      // update selection
      tiptapEditor.commands.selectAll();

      await waitUntilTransaction({
        number: 1,
        tiptapEditor,
        action() {
          resolvePromise(RESOLVED_ISSUE_HTML);
        },
      });

      expect(tiptapEditor.state.doc).toEqual(
        doc(
          p('Hello'),
          p(
            reference({
              referenceType: 'issue',
              originalText: '#1+',
              text: '500 error on MR approvers edit page (#1 - closed)',
              href: '/gitlab-org/gitlab/-/issues/1',
            }),
            ' ',
          ),
        ),
      );
    });
  });

  describe('when collaborating while a reference lookup is pending', () => {
    let localDoc;

    beforeEach(() => {
      localDoc = new Y.Doc();
      createEditor([Collaboration.configure({ document: localDoc })]);
      renderMarkdown.mockResolvedValue({ body: RESOLVED_MERGE_REQUEST_HTML });

      tiptapEditor.commands.setContent('<p>!1</p>');
      tiptapEditor.commands.setTextSelection(1);
    });

    afterEach(() => localDoc.destroy());

    const editOnPeer = (edit) => {
      const peerDoc = new Y.Doc();
      Y.applyUpdate(peerDoc, Y.encodeStateAsUpdate(localDoc));
      const paragraph = peerDoc.getXmlFragment('default').get(0);
      edit(paragraph.get(0));
      Y.applyUpdate(localDoc, Y.encodeStateAsUpdate(peerDoc));
      peerDoc.destroy();
    };

    describe('when a peer inserts text before the typed reference', () => {
      beforeEach(async () => {
        typeText('!1 ');
        editOnPeer((text) => text.insert(0, 'Earlier '));
        await waitForPromises();
      });

      it('converts the typed occurrence', () => {
        expect(tiptapEditor.state.doc).toEqual(
          doc(
            p(
              'Earlier ',
              reference({
                href: '/gitlab-org/gitlab/-/merge_requests/1',
                originalText: '!1',
                referenceType: 'merge_request',
                text: '!1 (merged)',
              }),
              ' !1',
            ),
          ),
        );
      });
    });

    describe.each`
      offset | insertion  | updatedReference
      ${2}   | ${'0'}     | ${'!10'}
      ${0}   | ${'other'} | ${'other!1'}
    `(
      'when a peer changes the reference to $updatedReference',
      ({ offset, insertion, updatedReference }) => {
        beforeEach(async () => {
          typeText('!1 ');
          editOnPeer((text) => text.insert(offset, insertion));
          await waitForPromises();
        });

        it('discards the lookup', () => {
          expect(tiptapEditor.state.doc).toEqual(doc(p(`${updatedReference} !1`)));
        });
      },
    );

    describe('when a peer deletes the typed reference', () => {
      beforeEach(async () => {
        typeText('!1 ');
        editOnPeer((text) => text.delete(0, '!1 '.length));
        await waitForPromises();
      });

      it('leaves the other occurrence as text', () => {
        expect(tiptapEditor.state.doc).toEqual(doc(p('!1')));
      });
    });
  });

  describe('parseHTML', () => {
    beforeEach(() => createEditor());

    it.each(BACKEND_REFERENCE_TYPES)(
      'parses an anchor with data-reference-type="%s" as a reference node',
      (referenceType) => {
        tiptapEditor.commands.setContent(
          `<p><a href="/path" class="gfm gfm-${referenceType}" data-reference-type="${referenceType}" data-original="ref">ref text</a></p>`,
        );

        expect(tiptapEditor.getJSON()).toEqual(
          doc(
            p(
              reference({
                className: `gfm gfm-${referenceType}`,
                referenceType,
                originalText: 'ref',
                href: '/path',
                text: 'ref text',
              }),
            ),
          ).toJSON(),
        );
      },
    );

    it('parses a label as a label reference node', () => {
      tiptapEditor.commands.setContent(RESOLVED_LABEL_HTML);

      expect(tiptapEditor.getJSON().content[0].content[0]).toMatchObject({
        type: 'referenceLabel',
        attrs: { referenceType: 'label', originalText: '~Aquanix', text: 'Aquanix' },
      });
    });

    it.each`
      description                                    | html                              | expectedDoc
      ${'a link to a file in the repository'}        | ${REPOSITORY_RELATIVE_LINK_HTML}  | ${() => doc(p('readme'))}
      ${'an image from the repository'}              | ${REPOSITORY_RELATIVE_IMAGE_HTML} | ${() => doc(p())}
      ${'an uploaded image'}                         | ${UPLOAD_IMAGE_HTML}              | ${() => doc(p())}
      ${'a link whose text differs from its target'} | ${LINK_REFERENCE_HTML}            | ${() => doc(p('the issue'))}
    `('does not parse $description as a reference', ({ html, expectedDoc }) => {
      tiptapEditor.commands.setContent(html);

      expect(tiptapEditor.getJSON()).toEqual(expectedDoc().toJSON());
    });
  });

  describe('when parsing a rendered reference', () => {
    beforeEach(() => createEditor());

    const renderedLabel = (original, name) =>
      `<p><span class="gl-label"><a href="/gitlab-org/gitlab/-/issues?label_name=${name}" class="gfm gfm-label has-tooltip gl-link gl-label-link" data-original="${original}" data-link="false" data-link-reference="false" data-reference-type="label"><span class="gl-label-text gl-label-text-light" style="background-color: #cc338b">${name}</span></a></span></p>`;
    const renderedReference = (type, original, content) =>
      `<p><a href="/path" class="gfm gfm-${type}" data-original="${original}" data-link="false" data-link-reference="false" data-reference-type="${type}">${content}</a></p>`;

    const parsedAttrs = (html) => {
      tiptapEditor.commands.setContent(html);

      return tiptapEditor.getJSON().content[0].content[0].attrs;
    };

    it.each`
      description                      | html                                                                                | originalText
      ${'a label with spaces'}         | ${renderedLabel('~&amp;quot;UX Paper Cuts&amp;quot;', 'UX Paper Cuts')}             | ${'~"UX Paper Cuts"'}
      ${'a label with an ampersand'}   | ${renderedLabel('~&amp;quot;Docs &amp;amp; Guides&amp;quot;', 'Docs &amp; Guides')} | ${'~"Docs & Guides"'}
      ${'a label with angle brackets'} | ${renderedLabel('~&amp;quot;a &amp;lt;b&amp;gt; c&amp;quot;', 'a &lt;b&gt; c')}     | ${'~"a <b> c"'}
      ${'a label without quotes'}      | ${renderedLabel('~bug', 'bug')}                                                     | ${'~bug'}
      ${'a milestone with spaces'}     | ${renderedReference('milestone', '%&amp;quot;Sprint 1&amp;quot;', '%Sprint 1')}     | ${'%"Sprint 1"'}
      ${'an issue'}                    | ${renderedReference('issue', '#1', '#1')}                                           | ${'#1'}
    `('decodes the HTML-escaped original text of $description', ({ html, originalText }) => {
      expect(parsedAttrs(html)).toMatchObject({ originalText });
    });

    describe('when the anchor has no data-original attribute', () => {
      it('keeps the original text empty', () => {
        expect(
          parsedAttrs(
            '<p><a href="/root" class="gfm gfm-project_member" data-reference-type="user">@root</a></p>',
          ),
        ).toMatchObject({ originalText: null });
      });
    });
  });
});
