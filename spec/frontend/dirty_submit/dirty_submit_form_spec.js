import { range as rge, throttle } from 'lodash-es';
import DirtySubmitForm from '~/dirty_submit/dirty_submit_form';
import { getInputValue, setInputValue, createForm } from './helper';

jest.mock('lodash-es', () => {
  const lodash = jest.requireActual('lodash-es');
  return {
    ...lodash,
    throttle: jest.fn((fn) => fn),
  };
});

function expectToToggleDisableOnDirtyUpdate(submit, input) {
  const originalValue = getInputValue(input);

  expect(submit.disabled).toBe(true);

  setInputValue(input, `${originalValue} changes`);
  expect(submit.disabled).toBe(false);
  setInputValue(input, originalValue);
  expect(submit.disabled).toBe(true);
}

describe('DirtySubmitForm', () => {
  describe('submit button tests', () => {
    it('disables submit until there are changes', () => {
      const { form, input, submit } = createForm();

      new DirtySubmitForm(form); // eslint-disable-line no-new

      expectToToggleDisableOnDirtyUpdate(submit, input);
    });

    describe('when initializing with a falsy value', () => {
      let input;
      let submit;

      beforeEach(() => {
        const formElements = createForm();
        ({ input, submit } = formElements);
        input.value = '';

        new DirtySubmitForm(formElements.form); // eslint-disable-line no-new
      });

      it('disables submit until there are changes', () => {
        expectToToggleDisableOnDirtyUpdate(submit, input);
      });
    });

    it('disables submit until there are changes for radio inputs', () => {
      const { form, input, submit } = createForm('radio');

      new DirtySubmitForm(form); // eslint-disable-line no-new

      expectToToggleDisableOnDirtyUpdate(submit, input);
    });

    it('disables submit until there are changes for checkbox inputs', () => {
      const { form, input, submit } = createForm('checkbox');

      new DirtySubmitForm(form); // eslint-disable-line no-new

      expectToToggleDisableOnDirtyUpdate(submit, input);
    });
  });

  describe('throttling tests', () => {
    beforeEach(() => {
      throttle.mockImplementation(jest.requireActual('lodash-es').throttle);
    });

    describe('when rapid changes are made to a single form element', () => {
      let updateDirtyInputSpy;

      beforeEach(() => {
        const { form, input } = createForm();
        updateDirtyInputSpy = jest.spyOn(new DirtySubmitForm(form), 'updateDirtyInput');

        rge(10).forEach((i) => {
          setInputValue(input, `change ${i}`, false);
        });

        jest.runOnlyPendingTimers();
      });

      it('throttles updates', () => {
        expect(updateDirtyInputSpy).toHaveBeenCalledTimes(1);
      });
    });

    describe('when rapid changes are made to different form elements', () => {
      const range = rge(10);
      let updateDirtyInputSpy;

      beforeEach(() => {
        const form = document.createElement('form');
        range.forEach((i) => {
          form.innerHTML += `<input type="text" name="input-${i}" class="js-input-${i}"/>`;
        });

        updateDirtyInputSpy = jest.spyOn(new DirtySubmitForm(form), 'updateDirtyInput');

        range.forEach((i) => {
          const input = form.querySelector(`.js-input-${i}`);
          setInputValue(input, `change`, false);
        });

        jest.runOnlyPendingTimers();
      });

      it('does not throttle updates', () => {
        expect(updateDirtyInputSpy).toHaveBeenCalledTimes(range.length);
      });
    });

    describe('when inputs listener is added', () => {
      let input;
      let inputsListener;
      let dirtySubmitForm;

      beforeEach(() => {
        const formElements = createForm();
        ({ input } = formElements);
        inputsListener = jest.fn();

        dirtySubmitForm = new DirtySubmitForm(formElements.form);
        dirtySubmitForm.addInputsListener(inputsListener);
      });

      describe('when changes are made to an input', () => {
        beforeEach(() => {
          setInputValue(input, 'new value');

          jest.runOnlyPendingTimers();
        });

        it('calls listener', () => {
          expect(inputsListener).toHaveBeenCalledTimes(1);
        });
      });

      describe('when inputs listener is removed', () => {
        beforeEach(() => {
          dirtySubmitForm.removeInputsListener(inputsListener);

          setInputValue(input, 'new value');

          jest.runOnlyPendingTimers();
        });

        it('does not call listener after an input changes', () => {
          expect(inputsListener).not.toHaveBeenCalled();
        });
      });
    });
  });
});
