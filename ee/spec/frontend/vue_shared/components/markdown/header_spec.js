import { GlTabs, GlDisclosureDropdown, GlListboxItem } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';

import HeaderComponent from '~/vue_shared/components/markdown/header.vue';
import AiActionsDropdown from 'ee/ai/components/ai_actions_dropdown.vue';
import SummarizeCodeChanges from 'ee/merge_requests/components/summarize_code_changes.vue';
import ToolbarMoreDropdown from '~/vue_shared/components/markdown/toolbar_more_dropdown.vue';

describe('Markdown field header component', () => {
  document.execCommand = jest.fn();

  let wrapper;

  const createWrapper = ({ props, provide = {}, attachTo = document.body } = {}) => {
    wrapper = shallowMountExtended(HeaderComponent, {
      attachTo,
      propsData: {
        previewMarkdown: false,
        ...props,
      },
      stubs: {
        GlTabs,
        AiActionsDropdown,
        GlDisclosureDropdown,
        GlListboxItem,
        SummarizeCodeChanges,
      },
      provide,
    });
  };

  const findAiActionsButton = () => wrapper.findComponent(AiActionsDropdown);

  describe.each([true, false])('when AI actions enabled is %s', (enabled) => {
    beforeEach(() => {
      createWrapper({
        provide: {
          legacyEditorAiActions: enabled ? [{ value: 'myAction', title: 'myAction' }] : [],
        },
      });
    });

    it(`${enabled ? 'renders' : 'does not render'} the "AI actions" dropdown`, () => {
      expect(findAiActionsButton().exists()).toBe(enabled);
    });
  });

  describe('when AI features are enabled and a generated content class is provided to the component', () => {
    const sha = 'abc123';
    const addendum = `

---

_This description was generated for revision ${sha} using AI_`;
    let gen;

    beforeEach(() => {
      gen = { setGeneratedContent: jest.fn(), showWarning: jest.fn() };

      setHTMLFixture(`<div class="md-area">
        <input id="merge_request_diff_head_sha" value="${sha}" />
        <textarea></textarea>
        <div id="root"></div>
      </div>`);

      createWrapper({
        attachTo: '#root',
        provide: {
          legacyEditorAiActions: [{ value: 'myAction', title: 'myAction' }],
          mrGeneratedContent: gen,
        },
      });
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    describe('and the AI Actions Dropdown reports a `replace` event', () => {
      it('sets the generated content with the correct value and shows the warning', () => {
        findAiActionsButton().vm.$emit('replace', 'other text');

        expect(gen.setGeneratedContent).toHaveBeenCalledWith(`other text${addendum}`);
        expect(gen.showWarning).toHaveBeenCalled();
      });
    });
  });

  describe('summarize code changes', () => {
    describe.each`
      previewMarkdown | canSummarizeChanges | exists
      ${true}         | ${true}             | ${false}
      ${true}         | ${false}            | ${false}
      ${false}        | ${true}             | ${true}
      ${false}        | ${false}            | ${false}
    `(
      'when previewMarkdown is $previewMarkdown and canSummarizeChanges is $canSummarizeChanges',
      ({ previewMarkdown, canSummarizeChanges, exists }) => {
        beforeEach(() => {
          createWrapper({
            props: {
              previewMarkdown,
            },
            provide: {
              projectId: 1,
              sourceBranch: 'branch',
              targetBranch: 'target',
              canSummarizeChanges,
            },
          });
        });

        it(`${exists ? 'renders' : 'does not render'} SummarizeCodeChanges`, () => {
          expect(wrapper.findComponent(SummarizeCodeChanges).exists()).toBe(exists);
        });
      },
    );
  });

  describe('toolbar more dropdown', () => {
    describe.each`
      previewMarkdown | exists
      ${true}         | ${false}
      ${false}        | ${true}
    `('when previewMarkdown is $previewMarkdown', ({ previewMarkdown, exists }) => {
      beforeEach(() => {
        createWrapper({
          props: {
            previewMarkdown,
          },
          provide: {
            projectId: 1,
            sourceBranch: 'branch',
            targetBranch: 'target',
          },
        });
      });

      it(`${exists ? 'renders' : 'does not render'} ToolbarMoreDropdown`, () => {
        expect(wrapper.findComponent(ToolbarMoreDropdown).exists()).toBe(exists);
      });
    });
  });
});
