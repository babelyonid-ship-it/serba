import { GlFormCheckbox } from '@gitlab/ui';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import SettingsForm from '~/admin/application_settings/dormant_project_deletion/components/form.vue';

describe('Form component', () => {
  let wrapper;

  const findEnabledCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findProjectDeletionSettings = () =>
    wrapper.findByTestId('dormant-project-deletion-settings');
  const findMinSizeGroup = () => wrapper.findByTestId('min-size-group');
  const findMinSizeInputGroupText = () => wrapper.findByTestId('min-size-input-group-text');
  const findMinSizeInput = () => wrapper.findByTestId('min-size-input');
  const findDeleteAfterMonthsGroup = () => wrapper.findByTestId('delete-after-months-group');
  const findDeleteAfterMonthsInputGroupText = () =>
    wrapper.findByTestId('delete-after-months-input-group-text');
  const findDeleteAfterMonthsInput = () =>
    wrapper.findComponentByTestId('delete-after-months-input');
  const findSendWarningEmailAfterMonthsGroup = () =>
    wrapper.findByTestId('send-warning-email-after-months-group');
  const findSendWarningEmailAfterMonthsInputGroupText = () =>
    wrapper.findByTestId('send-warning-email-after-months-input-group-text');
  const findSendWarningEmailAfterMonthsInput = () =>
    wrapper.findComponentByTestId('send-warning-email-after-months-input');

  const createComponent = (
    mountFn = shallowMountExtended,
    propsData = { deleteDormantProjects: true },
  ) => {
    wrapper = mountFn(SettingsForm, { propsData });
  };

  describe('Enable dormant project deletion', () => {
    it('has the checkbox', () => {
      createComponent();

      expect(findEnabledCheckbox().exists()).toBe(true);
    });

    describe.each([[true], [false]])('when the checkbox is %s', (visible) => {
      beforeEach(() => {
        createComponent(shallowMountExtended, { deleteDormantProjects: visible });
      });

      it(`sets the project deletion settings visibility to ${visible}`, () => {
        expect(findProjectDeletionSettings().exists()).toBe(visible);
      });
    });
  });

  describe('Minimum size for deletion', () => {
    beforeEach(() => {
      createComponent(mountExtended);
    });

    it('has the minimum size input', () => {
      expect(findMinSizeInput().exists()).toBe(true);
    });

    it('has the field description', () => {
      expect(findMinSizeGroup().text()).toContain('Delete dormant projects that exceed');
    });

    it('has the appended text on the field', () => {
      expect(findMinSizeInputGroupText().text()).toContain('MB');
    });

    describe.each`
      value    | valid
      ${'0'}   | ${true}
      ${'250'} | ${true}
      ${'-1'}  | ${false}
    `('when the minimum size input has a value of $value', ({ value, valid }) => {
      beforeEach(async () => {
        await findMinSizeInput().find('input').setValue(value);
      });

      it(`has validity ${valid}`, () => {
        expect(findMinSizeGroup().classes('is-valid')).toBe(valid);
        expect(findMinSizeInput().classes('is-valid')).toBe(valid);
      });
    });
  });

  describe('Delete project after', () => {
    beforeEach(() => {
      createComponent(mountExtended);
    });

    it('has the delete after months input', () => {
      expect(findDeleteAfterMonthsInput().exists()).toBe(true);
    });

    it('has the appended text on the field', () => {
      expect(findDeleteAfterMonthsInputGroupText().text()).toContain('months');
    });

    describe.each`
      value  | valid
      ${'0'} | ${false}
      ${'1'} | ${false /* Less than the default send warning email months */}
      ${'2'} | ${true}
    `('when the delete after months input has a value of $value', ({ value, valid }) => {
      beforeEach(async () => {
        await findDeleteAfterMonthsInput().find('input').setValue(value);
      });

      it(`has validity ${valid}`, () => {
        expect(findDeleteAfterMonthsGroup().classes('is-valid')).toBe(valid);
        expect(findDeleteAfterMonthsInput().classes('is-valid')).toBe(valid);
      });
    });
  });

  describe('Send warning email', () => {
    beforeEach(() => {
      createComponent(mountExtended);
    });

    it('has the send warning email after months input', () => {
      expect(findSendWarningEmailAfterMonthsInput().exists()).toBe(true);
    });

    it('has the field description', () => {
      expect(findSendWarningEmailAfterMonthsGroup().text()).toContain(
        'Send email to maintainers after project is dormant for',
      );
    });

    it('has the appended text on the field', () => {
      expect(findSendWarningEmailAfterMonthsInputGroupText().text()).toContain('months');
    });

    describe.each`
      value  | valid
      ${'2'} | ${true}
      ${'0'} | ${false}
    `('when the send warning email input has a value of $value', ({ value, valid }) => {
      beforeEach(async () => {
        await findSendWarningEmailAfterMonthsInput().find('input').setValue(value);
      });

      it(`has validity ${valid}`, () => {
        expect(findSendWarningEmailAfterMonthsGroup().classes('is-valid')).toBe(valid);
        expect(findSendWarningEmailAfterMonthsInput().classes('is-valid')).toBe(valid);
      });
    });
  });

  describe('HTML validity', () => {
    beforeEach(() => {
      createComponent(mountExtended, {
        dormantProjectsDeleteAfterMonths: 3,
        dormantProjectsSendWarningEmailAfterMonths: 2,
        deleteDormantProjects: true,
      });

      findDeleteAfterMonthsInput().vm.$el.setCustomValidity = jest.fn();
      findSendWarningEmailAfterMonthsInput().vm.$el.setCustomValidity = jest.fn();
    });

    describe('when Delete project after is set to <= Send warning email', () => {
      // Test case covering edge case customer bug: https://gitlab.com/gitlab-org/gitlab/-/issues/454772
      beforeEach(async () => {
        await findDeleteAfterMonthsInput().find('input').setValue(2);
      });

      it('sets the error, then clears it once Send warning email is set below Delete project after', async () => {
        expect(findDeleteAfterMonthsInput().vm.$el.setCustomValidity).toHaveBeenCalledWith(
          "You can't delete projects before the warning email is sent.",
        );

        await findSendWarningEmailAfterMonthsInput().find('input').setValue(1);

        expect(findDeleteAfterMonthsInput().vm.$el.setCustomValidity).toHaveBeenCalledWith('');
      });
    });

    describe('when Delete project after is set to 0', () => {
      beforeEach(async () => {
        await findDeleteAfterMonthsInput().find('input').setValue(0);
      });

      it('sets HTML error', () => {
        expect(findDeleteAfterMonthsInput().vm.$el.setCustomValidity).toHaveBeenCalledWith(
          "You can't delete projects before the warning email is sent.",
        );
      });
    });

    describe('when Send warning email is set to 0', () => {
      beforeEach(async () => {
        await findSendWarningEmailAfterMonthsInput().find('input').setValue(0);
      });

      it('sets HTML error', () => {
        expect(
          findSendWarningEmailAfterMonthsInput().vm.$el.setCustomValidity,
        ).toHaveBeenCalledWith('Setting must be greater than 0.');
      });
    });
  });
});
