import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import FilepathFormMediator from '~/blob/filepath_form_mediator';

describe('Template Selector Mediator', () => {
  let input;
  let mediator;
  let mountFilepathForm;
  const currentAction = 'create';
  const editor = jest.fn().mockImplementationOnce(() => ({
    getValue: jest.fn().mockImplementation(() => {}),
  }))();

  beforeEach(() => {
    setHTMLFixture(`
      <div class="file-editor">
        <input class="js-file-path-name-input" />
        <div class="js-filepath-error gl-hidden"></div>
      </div>
    `);
    input = document.querySelector('.js-file-path-name-input');
    mountFilepathForm = jest.fn();
    mediator = new FilepathFormMediator({
      editor,
      currentAction,
      projectId: jest.fn(),
      mountFilepathForm,
    });
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('initFilepathForm', () => {
    it('mounts the injected filepath form with the current action', () => {
      expect(mountFilepathForm).toHaveBeenCalledTimes(1);
      expect(mountFilepathForm).toHaveBeenCalledWith({
        action: currentAction,
        onTemplateSelected: expect.any(Function),
      });
    });

    it('delegates the template selection to selectTemplateFile', () => {
      jest.spyOn(mediator, 'selectTemplateFile').mockImplementation(() => {});
      const template = { key: 'Bash' };
      const type = { type: 'gitlab_ci_ymls', name: '.gitlab-ci.yml' };
      const clearSelectedTemplate = jest.fn();
      const stopLoading = jest.fn();

      const { onTemplateSelected } = mountFilepathForm.mock.calls[0][0];
      onTemplateSelected({ template, type, clearSelectedTemplate, stopLoading });

      expect(mediator.selectTemplateFile).toHaveBeenCalledWith(
        template,
        type,
        clearSelectedTemplate,
        stopLoading,
      );
    });
  });

  describe('setFilename', () => {
    const newFileName = 'foo';

    it('fills out the input field', () => {
      expect(input.value).toBe('');
      mediator.setFilename(newFileName);
      expect(input.value).toBe(newFileName);
    });

    describe.each`
      name           | newName        | shouldDispatch
      ${newFileName} | ${newFileName} | ${false}
      ${newFileName} | ${''}          | ${true}
      ${newFileName} | ${undefined}   | ${false}
      ${''}          | ${''}          | ${false}
      ${''}          | ${newFileName} | ${true}
      ${''}          | ${undefined}   | ${false}
    `('when current name is $name and newName is $newName', ({ name, newName, shouldDispatch }) => {
      let eventHandler;

      beforeEach(() => {
        input.value = name;
        eventHandler = jest.fn();
        input.addEventListener('input', eventHandler);

        mediator.setFilename(newName);
      });

      it('reacts correctly to the name change', () => {
        if (shouldDispatch) {
          expect(eventHandler).toHaveBeenCalledTimes(1);
        } else {
          expect(eventHandler).not.toHaveBeenCalled();
        }
      });
    });
  });

  describe('toggleValidationError', () => {
    const getErrorElement = () => document.querySelector('.js-filepath-error');
    const inputErrorClasses = ['is-invalid'];

    describe('when showError is true', () => {
      beforeEach(() => {
        mediator.toggleValidationError(true);
      });

      it('shows error state', () => {
        expect(getErrorElement().classList.contains('gl-hidden')).toBe(false);
        expect(input.classList).toContain(...inputErrorClasses);
      });
    });

    describe('when showError is false', () => {
      beforeEach(() => {
        mediator.toggleValidationError(false);
      });

      it('hides error state', () => {
        expect(getErrorElement().classList.contains('gl-hidden')).toBe(true);
        expect(input.classList).not.toContain(...inputErrorClasses);
      });
    });
  });
});
