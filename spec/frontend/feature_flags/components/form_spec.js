import { GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import Api from '~/api';
import Form from '~/feature_flags/components/form.vue';
import Strategy from '~/feature_flags/components/strategy.vue';
import {
  ROLLOUT_STRATEGY_ALL_USERS,
  ROLLOUT_STRATEGY_PERCENT_ROLLOUT,
} from '~/feature_flags/constants';
import RelatedIssuesRoot from '~/related_issues/components/related_issues_root.vue';
import { featureFlag, userList, allUsersStrategy } from '../mock_data';

jest.mock('~/api.js');

describe('feature flag form', () => {
  let wrapper;
  const requiredProps = {
    cancelPath: 'feature_flags',
    submitText: 'Create',
  };

  const requiredInjections = {
    environmentsEndpoint: '/environments.json',
    projectId: '1',
  };

  const factory = (props = {}, provide = {}) => {
    wrapper = extendedWrapper(
      shallowMount(Form, {
        propsData: { ...requiredProps, ...props },
        provide: {
          ...requiredInjections,
          ...provide,
        },
      }),
    );
  };

  beforeEach(() => {
    Api.fetchFeatureFlagUserLists.mockResolvedValue({ data: [] });
  });

  it('renders the provided submitText', () => {
    factory(requiredProps);

    expect(wrapper.find('.js-ff-submit').text()).toEqual(requiredProps.submitText);
  });

  it('renders the provided cancelPath', () => {
    factory(requiredProps);

    expect(wrapper.find('.js-ff-cancel').attributes('href')).toEqual(requiredProps.cancelPath);
  });

  it('does not render the related issues widget without the featureFlagIssuesEndpoint', () => {
    factory(requiredProps);

    expect(wrapper.findComponent(RelatedIssuesRoot).exists()).toBe(false);
  });

  describe('when the featureFlagIssuesEndpoint is provided', () => {
    beforeEach(() => {
      factory(
        {},
        {
          ...requiredInjections,
          featureFlagIssuesEndpoint: '/some/endpoint',
        },
      );
    });

    it('renders the related issues widget', () => {
      expect(wrapper.findComponent(RelatedIssuesRoot).exists()).toBe(true);
    });
  });

  describe.each`
    canCreate | canDelete | canAdmin
    ${true}   | ${true}   | ${true}
    ${true}   | ${false}  | ${false}
    ${false}  | ${true}   | ${false}
    ${false}  | ${false}  | ${false}
  `(
    'when canCreate is $canCreate and canDelete is $canDelete',
    ({ canCreate, canDelete, canAdmin }) => {
      beforeEach(() => {
        factory(
          {},
          {
            ...requiredInjections,
            featureFlagIssuesEndpoint: '/some/endpoint',
            canCreateFeatureFlagIssueLink: canCreate,
            canDeleteFeatureFlagIssueLink: canDelete,
          },
        );
      });

      it(`sets canAdmin to ${canAdmin} on the related issues widget`, () => {
        expect(wrapper.findComponent(RelatedIssuesRoot).props('canAdmin')).toBe(canAdmin);
      });
    },
  );

  describe('without provided data', () => {
    beforeEach(() => {
      factory(requiredProps);
    });

    it('renders the name input text', () => {
      expect(wrapper.find('#feature-flag-name').exists()).toBe(true);
    });

    it('renders the description textarea', () => {
      expect(wrapper.find('#feature-flag-description').exists()).toBe(true);
    });
  });

  describe('with strategies', () => {
    beforeEach(() => {
      Api.fetchFeatureFlagUserLists.mockResolvedValue({ data: [userList] });
      factory({
        ...requiredProps,
        name: featureFlag.name,
        description: featureFlag.description,
        active: true,
        strategies: [
          {
            type: ROLLOUT_STRATEGY_PERCENT_ROLLOUT,
            parameters: { percentage: '30' },
            scopes: [],
          },
          {
            type: ROLLOUT_STRATEGY_ALL_USERS,
            parameters: {},
            scopes: [{ environment_scope: 'review/*' }],
          },
        ],
      });
    });

    it('shows the strategy component', () => {
      const strategy = wrapper.findComponent(Strategy);
      expect(strategy.exists()).toBe(true);
      expect(strategy.props('strategy')).toEqual({
        type: ROLLOUT_STRATEGY_PERCENT_ROLLOUT,
        parameters: { percentage: '30' },
        scopes: [],
      });
    });

    it('shows one strategy component per strategy', () => {
      expect(wrapper.findAllComponents(Strategy)).toHaveLength(2);
    });

    describe('when clicking the Add button', () => {
      beforeEach(async () => {
        wrapper.findComponent(GlButton).vm.$emit('click');

        await nextTick();
      });

      it('adds an all users strategy', () => {
        const strategies = wrapper.findAllComponents(Strategy);

        expect(strategies).toHaveLength(3);
        expect(strategies.at(2).props('strategy')).toEqual(allUsersStrategy);
      });
    });

    it('removes a strategy on delete', async () => {
      const strategy = {
        type: ROLLOUT_STRATEGY_PERCENT_ROLLOUT,
        parameters: { percentage: '30' },
        scopes: [],
      };
      wrapper.findComponent(Strategy).vm.$emit('delete');
      await nextTick();
      expect(wrapper.findAllComponents(Strategy)).toHaveLength(1);
      expect(wrapper.findComponent(Strategy).props('strategy')).not.toEqual(strategy);
    });

    it('removes a strategy on delete with numbered id', async () => {
      factory({
        strategies: [
          {
            shouldBeDestroyed: false,
            type: ROLLOUT_STRATEGY_PERCENT_ROLLOUT,
            parameters: { percentage: '30' },
            scopes: [],
            id: 1,
          },
        ],
      });

      wrapper.findComponent(Strategy).vm.$emit('delete');

      await nextTick();

      expect(wrapper.findAllComponents(Strategy)).toHaveLength(0);
    });
  });
});
