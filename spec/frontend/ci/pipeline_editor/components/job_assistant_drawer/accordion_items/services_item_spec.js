import { GlLink, GlSprintf } from '@gitlab/ui';
import ServicesItem from '~/ci/pipeline_editor/components/job_assistant_drawer/accordion_items/services_item.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  HELP_PATHS,
  JOB_TEMPLATE,
} from '~/ci/pipeline_editor/components/job_assistant_drawer/constants';

describe('Services item', () => {
  let wrapper;

  const findLink = () => wrapper.findComponent(GlLink);
  const findServiceNameInputByIndex = (index) =>
    wrapper.findComponentByTestId(`service-name-input-${index}`);
  const findServiceEntrypointInputByIndex = (index) =>
    wrapper.findComponentByTestId(`service-entrypoint-input-${index}`);
  const findDeleteItemButtonByIndex = (index) =>
    wrapper.findComponentByTestId(`delete-job-service-button-${index}`);
  const findAddItemButton = () => wrapper.findComponentByTestId('add-job-service-button');

  const dummyServiceName = 'a';
  const dummyServiceEntrypoint = ['b', 'c'];

  const createComponent = ({ job = JSON.parse(JSON.stringify(JOB_TEMPLATE)) } = {}) => {
    wrapper = shallowMountExtended(ServicesItem, {
      propsData: {
        job,
      },
      stubs: {
        GlSprintf,
      },
    });
  };

  it('should render help links with correct hrefs', () => {
    createComponent();

    expect(findLink().attributes('href')).toEqual(HELP_PATHS.servicesHelpPath);
  });

  it('does not emit update job event initially', () => {
    createComponent();

    expect(wrapper.emitted('update-job')).toBeUndefined();
  });

  describe('when filling inputs', () => {
    beforeEach(() => {
      createComponent();

      findServiceNameInputByIndex(0).vm.$emit('input', dummyServiceName);
    });

    it('should emit update job event', () => {
      expect(wrapper.emitted('update-job')).toHaveLength(1);
      expect(wrapper.emitted('update-job')[0]).toEqual(['services[0].name', dummyServiceName]);

      findServiceEntrypointInputByIndex(0).vm.$emit('input', dummyServiceEntrypoint.join('\n'));

      expect(wrapper.emitted('update-job')).toHaveLength(2);
      expect(wrapper.emitted('update-job')[1]).toEqual([
        'services[0].entrypoint',
        dummyServiceEntrypoint,
      ]);
    });
  });

  describe('when click add item button', () => {
    beforeEach(() => {
      createComponent();

      findAddItemButton().vm.$emit('click');
    });

    it('should emit update job event', () => {
      expect(wrapper.emitted('update-job')).toHaveLength(1);
      expect(wrapper.emitted('update-job')[0]).toEqual([
        'services[1]',
        { name: '', entrypoint: [''] },
      ]);
    });
  });

  describe('when click delete item button', () => {
    beforeEach(() => {
      createComponent({
        job: {
          services: [
            { name: 'a', entrypoint: ['a'] },
            { name: 'b', entrypoint: ['b'] },
          ],
        },
      });

      findDeleteItemButtonByIndex(0).vm.$emit('click');
    });

    it('should emit update job event', () => {
      expect(wrapper.emitted('update-job')).toHaveLength(1);
      expect(wrapper.emitted('update-job')[0]).toEqual(['services[0]']);
    });
  });

  describe('when there is only one service', () => {
    beforeEach(() => {
      createComponent();
    });

    it('should not show delete item button', () => {
      expect(findDeleteItemButtonByIndex(0).exists()).toBe(false);
    });
  });
});
