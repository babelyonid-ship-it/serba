import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import { validateProjectName } from '~/projects/project_name_validation';

describe('Project name validation', () => {
  describe('with DOM', () => {
    let input;
    let error;
    let description;

    beforeEach(() => {
      setHTMLFixture(`
        <form class="js-general-settings-form">
          <input id="project_name_edit" aria-invalid="false" aria-describedby="js-project-name-edit-description" />
          <small id="js-project-name-edit-description">Help text</small>
          <div class="gl-field-error gl-hidden" id="js-project-name-edit-error" role="alert"></div>
        </form>
      `);

      input = document.querySelector('#project_name_edit');
      error = document.querySelector('#js-project-name-edit-error');
      description = document.querySelector('#js-project-name-edit-description');
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    describe('validateProjectName', () => {
      describe('when the name is invalid', () => {
        let result;

        beforeEach(() => {
          input.value = '.invalid';
          result = validateProjectName(input, error, description);
        });

        it('shows the error and sets ARIA attributes', () => {
          expect(result).toBe(true);
          expect(error.innerText).toBe(
            'Project name must start with a letter, digit, basic emoji, or underscore.',
          );
          expect(error.classList.contains('gl-hidden')).toBe(false);
          expect(description.classList.contains('gl-hidden')).toBe(true);
          expect(input.getAttribute('aria-invalid')).toBe('true');
          expect(input.getAttribute('aria-describedby')).toBe('js-project-name-edit-error');
        });
      });

      describe('when the name is empty', () => {
        let result;

        beforeEach(() => {
          input.value = '   ';
          result = validateProjectName(input, error, description);
        });

        it('shows the required error', () => {
          expect(result).toBe(true);
          expect(error.innerText).toBe('Project name is required.');
        });
      });

      describe('when the name is valid', () => {
        let result;

        beforeEach(() => {
          input.value = 'valid-name';
          result = validateProjectName(input, error, description);
        });

        it('hides the error and restores the description', () => {
          expect(result).toBe(false);
          expect(error.classList.contains('gl-hidden')).toBe(true);
          expect(description.classList.contains('gl-hidden')).toBe(false);
          expect(input.getAttribute('aria-invalid')).toBe('false');
          expect(input.getAttribute('aria-describedby')).toBe('js-project-name-edit-description');
        });
      });

      describe('when no description is provided and the name is valid', () => {
        beforeEach(() => {
          input.value = 'valid-name';
          validateProjectName(input, error, null);
        });

        it('removes aria-describedby', () => {
          expect(input.getAttribute('aria-describedby')).toBe(null);
        });
      });

      describe('when the error element is missing', () => {
        it('returns false', () => {
          expect(validateProjectName(input, null, description)).toBe(false);
        });
      });
    });
  });
});
