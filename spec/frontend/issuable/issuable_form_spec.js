import $ from 'jquery';
import Autosave from '~/autosave';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import IssuableForm from '~/issuable/issuable_form';
import setWindowLocation from 'helpers/set_window_location_helper';
import { mockTracking } from 'helpers/tracking_helper';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import { TEST_HOST } from 'helpers/test_constants';
import waitForPromises from 'helpers/wait_for_promises';
import { confirmAction } from '~/lib/utils/confirm_via_gl_modal/confirm_via_gl_modal';
import { getSaveableFormChildren } from './helpers';

jest.mock('~/autosave');
jest.mock('~/lib/utils/confirm_via_gl_modal/confirm_via_gl_modal');
confirmAction.mockResolvedValueOnce(false);

const createIssuable = (form) => {
  return new IssuableForm(form);
};

describe('IssuableForm', () => {
  let trackingSpy;
  let $form;
  let instance;

  useLocalStorageSpy();

  beforeEach(() => {
    setHTMLFixture(`
      <form>
        <input name="[title]" />
        <input type="checkbox" class="js-toggle-draft" />
        <textarea name="[description]"></textarea>
      </form>
    `);
    $form = $('form');
    trackingSpy = mockTracking(undefined, null, jest.spyOn);
  });

  afterEach(() => {
    resetHTMLFixture();
    $form = null;
    instance = null;
  });

  describe('autosave', () => {
    let $title;

    beforeEach(() => {
      $title = $form.find('input[name*="[title]"]').get(0);
    });

    afterEach(() => {
      $title = null;
    });

    describe('initAutosave', () => {
      it('calls initAutosave', () => {
        const initAutosave = jest.spyOn(IssuableForm.prototype, 'initAutosave');
        createIssuable($form);

        expect(initAutosave).toHaveBeenCalledTimes(1);
      });

      it('creates autosave with the searchTerm included', () => {
        setWindowLocation('https://gitlab.test/foo?bar=true');
        createIssuable($form);

        expect(Autosave).toHaveBeenCalledWith(
          $title,
          ['/foo', 'bar=true', 'title'],
          'autosave//foo/bar=true=title',
        );
      });

      it("creates autosave fields without the searchTerm if it's an issue new form", () => {
        setWindowLocation('https://gitlab.test/issues/new?bar=true');
        $form.attr('data-new-issue-path', '/issues/new');
        createIssuable($form);

        expect(Autosave).toHaveBeenCalledWith(
          $title,
          ['/issues/new', '', 'title'],
          'autosave//issues/new/bar=true=title',
        );
      });

      describe.each([
        {
          id: 'confidential',
          input: '<input type="checkbox" name="issue[confidential]"/>',
          selector: 'input[name*="[confidential]"]',
        },
        {
          id: 'due_date',
          input: '<input type="text" name="issue[due_date]"/>',
          selector: 'input[name*="[due_date]"]',
        },
      ])('when $id input exist', ({ id, input, selector }) => {
        let $input;

        beforeEach(() => {
          $form.append(input);
          // eslint-disable-next-line unicorn/no-array-callback-reference -- jQuery expects a selector.
          $input = $form.find(selector);
          createIssuable($form);
        });

        it(`creates ${id} autosave`, () => {
          const children = getSaveableFormChildren($form[0]);

          // description autosave is being handled separately
          // hence we're using children.length - 1
          expect(Autosave).toHaveBeenCalledTimes(children.length - 1);
          expect(Autosave).toHaveBeenLastCalledWith(
            $input.get(0),
            ['/', '', id],
            `autosave///=${id}`,
          );
        });
      });
    });

    describe('resetAutosave', () => {
      it('calls reset on title', () => {
        instance = createIssuable($form);

        instance.resetAutosave();

        expect(instance.autosaves.get('title').reset).toHaveBeenCalledTimes(1);
      });

      describe('when submit', () => {
        let resetAutosave;

        beforeEach(async () => {
          resetAutosave = jest.spyOn(IssuableForm.prototype, 'resetAutosave');
          createIssuable($form);

          $form.submit();
          await waitForPromises();
        });

        it('resets autosave', () => {
          expect(resetAutosave).toHaveBeenCalledTimes(1);
        });
      });

      it('resets autosave on elements with the .js-reset-autosave class', () => {
        const resetAutosave = jest.spyOn(IssuableForm.prototype, 'resetAutosave');
        $form.append('<a class="js-reset-autosave">Cancel</a>');
        createIssuable($form);

        $form.find('.js-reset-autosave').trigger('click');

        expect(resetAutosave).toHaveBeenCalledTimes(1);
      });

      describe.each([
        { id: 'confidential', input: '<input type="checkbox" name="issue[confidential]"/>' },
        { id: 'due_date', input: '<input type="text" name="issue[due_date]"/>' },
      ])('when $id input exist', ({ id, input }) => {
        beforeEach(() => {
          $form.append(input);
          instance = createIssuable($form);
          instance.resetAutosave();
        });

        it(`calls reset on autosave ${id}`, () => {
          expect(instance.autosaves.get(id).reset).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  describe('draft', () => {
    let titleField;
    let toggleDraft;

    beforeEach(() => {
      instance = createIssuable($form);
      titleField = document.querySelector('input[name="[title]"]');
      toggleDraft = document.querySelector('input.js-toggle-draft');
    });

    describe('removeDraft', () => {
      it.each`
        prefix
        ${'draFT: '}
        ${'  [DRaft] '}
        ${'drAft:'}
        ${'[draFT]'}
        ${'(draft) '}
        ${' (DrafT)'}
        ${'draft: [draft] (draft)'}
      `('removes "$prefix" from the beginning of the title', ({ prefix }) => {
        titleField.value = `${prefix}The Issuable's Title Value`;

        instance.removeDraft();

        expect(titleField.value).toBe("The Issuable's Title Value");
      });
    });

    describe('addDraft', () => {
      it("properly adds the work in progress prefix to the Issuable's title", () => {
        titleField.value = "The Issuable's Title Value";

        instance.addDraft();

        expect(titleField.value).toBe("Draft: The Issuable's Title Value");
      });
    });

    describe('isMarkedDraft', () => {
      it.each`
        title                                 | expected
        ${'draFT: something is happening'}    | ${true}
        ${'draft something is happening'}     | ${false}
        ${'something is happening to drafts'} | ${false}
        ${'something is happening'}           | ${false}
      `('returns $expected with "$title"', ({ title, expected }) => {
        titleField.value = title;

        expect(instance.isMarkedDraft()).toBe(expected);
      });
    });

    describe('readDraftStatus', () => {
      describe.each`
        title                | checked
        ${'Draft: my title'} | ${true}
        ${'my title'}        | ${false}
      `('when the title is $title', ({ title, checked }) => {
        beforeEach(() => {
          titleField.value = title;

          instance.readDraftStatus();
        });

        it(`sets the draft checkbox checked status to ${checked}`, () => {
          expect(toggleDraft.checked).toBe(checked);
        });
      });
    });

    describe('writeDraftStatus', () => {
      describe.each`
        checked  | title
        ${true}  | ${'Draft: my title'}
        ${false} | ${'my title'}
      `('when the draft checkbox checked status is $checked', ({ checked, title }) => {
        beforeEach(() => {
          titleField.value = 'my title';
          toggleDraft.checked = checked;

          instance.writeDraftStatus();
        });

        it(`updates the title to ${title}`, () => {
          expect(titleField.value).toBe(title);
        });
      });
    });
  });

  describe('Checks for sensitive token', () => {
    let issueDescription;
    const sensitiveMessage = 'token: glpat-1234567890abcdefghij';

    beforeEach(() => {
      issueDescription = $form.find('textarea[name*="[description]"]').get(0);
    });

    afterEach(() => {
      issueDescription = null;
    });

    describe('when no token is present', () => {
      let handleSubmit;
      let resetAutosave;

      beforeEach(async () => {
        issueDescription.value = 'sample message';

        handleSubmit = jest.spyOn(IssuableForm.prototype, 'handleSubmit');
        resetAutosave = jest.spyOn(IssuableForm.prototype, 'resetAutosave');
        createIssuable($form);

        $form.submit();
        await waitForPromises();
      });

      it('submits the form', () => {
        expect(handleSubmit).toHaveBeenCalled();
        expect(resetAutosave).toHaveBeenCalled();
      });
    });

    it.each`
      windowLocation                                        | property          | localStorageValue  | value
      ${'/gitlab-org/gitlab/-/issues/412699'}               | ${'Issue'}        | ${'contentEditor'} | ${1}
      ${'/gitlab-org/gitlab/-/merge_requests/125979/diffs'} | ${'MergeRequest'} | ${'contentEditor'} | ${1}
      ${'/groups/gitlab-org/-/milestones/8/edit'}           | ${'Other'}        | ${'contentEditor'} | ${1}
      ${'/gitlab-org/gitlab/-/issues/412699'}               | ${'Issue'}        | ${'markdownField'} | ${0}
      ${'/gitlab-org/gitlab/-/merge_requests/125979/diffs'} | ${'MergeRequest'} | ${'markdownField'} | ${0}
      ${'/groups/gitlab-org/-/milestones/8/edit'}           | ${'Other'}        | ${'markdownField'} | ${0}
    `('tracks event on form submit', ({ windowLocation, property, localStorageValue, value }) => {
      setWindowLocation(`${TEST_HOST}/${windowLocation}`);
      localStorage.setItem('gl-markdown-editor-mode', localStorageValue);

      issueDescription.value = 'sample message';

      createIssuable($form);

      $form.submit();

      expect(trackingSpy).toHaveBeenCalledWith(undefined, 'save_markdown', {
        label: value ? 'rich_text_editor' : 'markdown_editor',
        property,
      });
    });

    describe('when token is present', () => {
      let handleSubmit;
      let resetAutosave;

      beforeEach(async () => {
        issueDescription.value = sensitiveMessage;

        handleSubmit = jest.spyOn(IssuableForm.prototype, 'handleSubmit');
        resetAutosave = jest.spyOn(IssuableForm.prototype, 'resetAutosave');
        createIssuable($form);

        $form.submit();
        await waitForPromises();
      });

      it('prevents form submission', () => {
        expect(handleSubmit).toHaveBeenCalled();
        expect(resetAutosave).not.toHaveBeenCalled();
        expect(confirmAction).toHaveBeenCalledWith(
          '',
          expect.objectContaining({ title: 'Warning: Potential secret detected' }),
        );
      });
    });
  });

  describe('Submit button loading state', () => {
    let submitButton;

    beforeEach(() => {
      submitButton = document.createElement('button');
      submitButton.type = 'submit';
      submitButton.classList.add('js-issuable-submit-button');
      submitButton.innerHTML = '<span class="gl-button-text">Create merge request</span>';
      $form.get(0).appendChild(submitButton);
    });

    describe('when submitting', () => {
      beforeEach(async () => {
        const issueDescription = $form.find('textarea[name*="[description]"]').get(0);
        issueDescription.value = 'sample message';

        createIssuable($form);

        $form.submit();
        await waitForPromises();
      });

      it('disables the submit button and prepends a loading icon', () => {
        expect(submitButton.disabled).toBe(true);
        expect(submitButton.firstElementChild.querySelector('.gl-spinner')).not.toBeNull();
      });
    });

    describe('showSubmitLoading', () => {
      it('disables the button and prepends a loading icon', () => {
        instance = createIssuable($form);

        instance.showSubmitLoading();

        expect(submitButton.disabled).toBe(true);
        expect(submitButton.firstElementChild.querySelector('.gl-spinner')).not.toBeNull();
      });

      it('does not add a second spinner if the submit button is already disabled', () => {
        instance = createIssuable($form);

        instance.showSubmitLoading();
        instance.showSubmitLoading();

        expect(submitButton.querySelectorAll('.gl-spinner')).toHaveLength(1);
      });

      describe('when the submit button is not present', () => {
        beforeEach(() => {
          submitButton.remove();
          instance = createIssuable($form);
        });

        it('does nothing', () => {
          expect(() => instance.showSubmitLoading()).not.toThrow();
        });
      });
    });
  });
});
