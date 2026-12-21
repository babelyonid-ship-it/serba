import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import axios from '~/lib/utils/axios_utils';
import CompareApp from '~/merge_requests/components/compare_app.vue';
import CompareDropdown from '~/merge_requests/components/compare_dropdown.vue';

let wrapper;
let mock;

function factory(provideData = {}) {
  wrapper = shallowMountExtended(CompareApp, {
    provide: {
      inputs: {
        project: {
          id: 'project',
          name: 'project',
        },
        branch: {
          id: 'branch',
          name: 'branch',
        },
      },
      branchCommitPath: '/commit',
      toggleClass: {
        project: 'project',
        branch: 'branch',
      },
      i18n: {
        projectLabel: 'Target project',
        branchLabel: 'Target branch',
        projectHeaderText: 'Project',
        branchHeaderText: 'Branch',
      },
      ...provideData,
    },
  });
}

const findCommitBox = () => wrapper.findByTestId('commit-box');

describe('Merge requests compare app component', () => {
  beforeEach(() => {
    mock = new MockAdapter(axios);
    mock.onGet('/commit').reply(HTTP_STATUS_OK, 'commit content');
  });

  afterEach(() => {
    mock.restore();
  });

  describe('dropdown labels', () => {
    beforeEach(() => {
      factory();
    });

    it.each`
      index | inputId      | label
      ${0}  | ${'project'} | ${'Target project'}
      ${1}  | ${'branch'}  | ${'Target branch'}
    `('passes the $label label to the $inputId dropdown', ({ index, inputId, label }) => {
      expect(wrapper.findAllComponents(CompareDropdown).at(index).props()).toMatchObject({
        inputId,
        label,
      });
    });
  });

  describe('when selected branch is empty', () => {
    let commitBox;

    beforeEach(() => {
      factory({
        currentBranch: {
          text: '',
          value: '',
        },
      });
      commitBox = findCommitBox();
    });

    it('shows commit box', () => {
      expect(commitBox.exists()).toBe(true);
      expect(commitBox.text()).toBe('Select a branch to compare');
    });
  });

  it('emits select-branch on selected event', () => {
    factory({
      currentBranch: {
        text: '',
        value: '',
      },
    });

    wrapper.findComponentByTestId('compare-dropdown').vm.$emit('selected', { value: 'main' });

    expect(wrapper.emitted('select-branch')).toEqual([['main']]);
  });

  describe('currentBranch watcher', () => {
    it('changes selected value', async () => {
      factory({
        currentBranch: {
          text: '',
          value: '',
        },
      });

      expect(findCommitBox().text()).toBe('Select a branch to compare');

      wrapper.setProps({ currentBranch: { text: 'main', value: 'main ' } });

      await waitForPromises();

      expect(findCommitBox().text()).toBe('commit content');
    });
  });
});
