import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import MethodStep from 'ee/compliance_dashboard/components/frameworks_report/wizard/steps/method_step.vue';

describe('MethodStep', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(MethodStep, {
      provide: {
        frameworkImportUrl: '/import',
      },
    });
  };

  const findBlankPanel = () => wrapper.findByTestId('method-blank_framework');
  const findTemplatePanel = () => wrapper.findByTestId('method-from_template');
  const findImportPanel = () => wrapper.findByTestId('method-import_framework');

  beforeEach(() => createComponent());

  it('renders the blank, from-template, and import panels', () => {
    expect(findBlankPanel().exists()).toBe(true);
    expect(findTemplatePanel().exists()).toBe(true);
    expect(findImportPanel().exists()).toBe(true);
  });

  describe('when the blank panel is clicked', () => {
    beforeEach(async () => {
      await findBlankPanel().trigger('click');
    });

    it('emits select-blank', () => {
      expect(wrapper.emitted('select-blank')).toEqual([[]]);
    });
  });

  describe('when the template panel is clicked', () => {
    beforeEach(async () => {
      await findTemplatePanel().trigger('click');
    });

    it('emits select-template', () => {
      expect(wrapper.emitted('select-template')).toEqual([[]]);
    });
  });
});
