import VueApollo from 'vue-apollo';
import Vue, { nextTick } from 'vue';
import { GlBadge } from '@gitlab/ui';
import enabledKeys from 'test_fixtures/deploy_keys/enabled_keys.json';
import availablePublicKeys from 'test_fixtures/deploy_keys/available_public_keys.json';
import { createAlert } from '~/alert';
import { mapDeployKey } from '~/deploy_keys/graphql/resolvers';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import key from '~/deploy_keys/components/key.vue';
import ActionBtn from '~/deploy_keys/components/action_btn.vue';
import { getTimeago, localeDateFormat } from '~/lib/utils/datetime_utility';

jest.mock('~/alert');

Vue.use(VueApollo);

describe('Deploy keys key', () => {
  let wrapper;
  let currentScopeMock;

  const findEditLink = () => wrapper.findByRole('link', { name: 'Edit' });
  const findDisableButton = () => wrapper.findByRole('button', { name: 'Disable' });

  const createComponent = async (propsData) => {
    const resolvers = {
      Query: {
        currentScope: currentScopeMock,
      },
    };

    const apolloProvider = createMockApollo([], resolvers);
    wrapper = mountExtended(key, {
      propsData: {
        endpoint: 'https://test.host/dummy/endpoint',
        ...propsData,
      },
      apolloProvider,
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
    await nextTick();
  };

  beforeEach(() => {
    currentScopeMock = jest.fn();
  });

  describe('enabled key', () => {
    const deployKey = mapDeployKey(enabledKeys.keys[0]);

    beforeEach(() => {
      currentScopeMock.mockReturnValue('enabledKeys');
    });

    it('renders the keys title', async () => {
      await createComponent({ deployKey });

      expect(wrapper.findByTestId('key-title-content').text()).toContain(deployKey.title);
    });

    it('renders human friendly formatted created date', async () => {
      await createComponent({ deployKey });

      expect(wrapper.find(`time[datetime="${deployKey.createdAt}"]`).text()).toBe(
        getTimeago().format(deployKey.createdAt),
      );
    });

    it('renders human friendly expiration date', async () => {
      const expiresAt = new Date();
      await createComponent({
        deployKey: { ...deployKey, expiresAt },
      });

      expect(wrapper.find(`time[datetime="${expiresAt}"]`).text()).toBe(
        getTimeago().format(expiresAt),
      );
    });
    it('shows tooltip for expiration date', async () => {
      const expiresAt = new Date();
      await createComponent({
        deployKey: { ...deployKey, expiresAt },
      });

      const expiryComponent = wrapper.findByTestId('expires-at-tooltip');
      const tooltip = getBinding(expiryComponent.element, 'gl-tooltip');
      expect(tooltip).toBeDefined();
      expect(expiryComponent.attributes('title')).toBe(
        `${localeDateFormat.asDateTimeFullWithWeekday.format(expiresAt)}`,
      );
    });

    describe('when there is no expiration date', () => {
      beforeEach(async () => {
        await createComponent({
          deployKey: { ...deployKey, expiresAt: null },
        });
      });

      it('renders the never-expires label', () => {
        expect(wrapper.findByTestId('expires-never').exists()).toBe(true);
      });
    });

    it('shows the edit link', async () => {
      await createComponent({ deployKey });

      expect(findEditLink().exists()).toBe(true);
      expect(findEditLink().findByTestId('pencil-icon').exists()).toBe(true);
    });

    describe('when the project is not deletable', () => {
      beforeEach(async () => {
        await createComponent({ deployKey });
        await waitForPromises();
      });

      it('shows the disable button', () => {
        expect(findDisableButton().exists()).toBe(true);
        expect(findDisableButton().findByTestId('cancel-icon').exists()).toBe(true);
      });
    });

    describe('when the project is deletable', () => {
      beforeEach(async () => {
        await createComponent({
          deployKey: { ...deployKey, destroyedWhenOrphaned: true, almostOrphaned: true },
        });
        await waitForPromises();
      });

      it('shows the remove button', () => {
        const removeButton = wrapper.findByRole('button', { name: 'Remove' });
        expect(removeButton.exists()).toBe(true);
        expect(removeButton.findByTestId('remove-icon').exists()).toBe(true);
      });
    });
  });

  describe('deploy key labels', () => {
    const deployKey = mapDeployKey(enabledKeys.keys[0]);
    const deployKeysProjects = [...deployKey.deployKeysProjects];
    const findFirstProjectLink = () =>
      wrapper.findByRole('link', { name: deployKey.deployKeysProjects[0].project.fullName });
    const findExpandLink = () =>
      wrapper.findByRole('link', { name: `+${deployKey.deployKeysProjects.length - 1} others` });

    describe('when the key has write access', () => {
      beforeEach(async () => {
        deployKeysProjects[0] = { ...deployKeysProjects[0], canPush: true };
        await createComponent({ deployKey: { ...deployKey, deployKeysProjects } });
      });

      it('shows the write access title', () => {
        expect(findFirstProjectLink().attributes('title')).toBe(
          'Grant write permissions to this key',
        );
      });
    });

    describe('when the key has read access only', () => {
      beforeEach(async () => {
        deployKeysProjects[0] = { ...deployKeysProjects[0], canPush: false };
        await createComponent({ deployKey: { ...deployKey, deployKeysProjects } });
      });

      it('shows the read-only access title', () => {
        expect(findFirstProjectLink().attributes('title')).toBe('Read access only');
      });
    });

    it('shows an expand link if more than two projects', async () => {
      await createComponent({ deployKey });

      expect(wrapper.findAllComponents(GlBadge)).toHaveLength(2);
      expect(findExpandLink().attributes('title')).toContain('Expand');
    });

    it('expands all project labels after click', async () => {
      await createComponent({ deployKey });
      await findExpandLink().trigger('click');

      expect(wrapper.findAllComponents(GlBadge)).toHaveLength(deployKey.deployKeysProjects.length);
      expect(findExpandLink().exists()).toBe(false);
    });

    it('shows two projects', async () => {
      await createComponent({
        deployKey: { ...deployKey, deployKeysProjects: [...deployKeysProjects].slice(0, 2) },
      });

      const labels = wrapper.findAllComponents(GlBadge);

      expect(labels).toHaveLength(2);
      expect(labels.at(1).text()).toContain(deployKey.deployKeysProjects[1].project.fullName);
    });
  });

  describe('public keys', () => {
    const deployKey = mapDeployKey(availablePublicKeys.keys[0]);

    it('renders deploy keys without any enabled projects', async () => {
      await createComponent({ deployKey: { ...deployKey, deployKeysProjects: [] } });

      expect(wrapper.findByTestId('deploy-project-list').text()).toBe('None');
    });

    it('shows enable button', async () => {
      await createComponent({ deployKey });
      expect(wrapper.findByRole('button', { name: 'Enable' }).exists()).toBe(true);
    });

    it('shows an error on enable failure', async () => {
      await createComponent({ deployKey });

      const error = new Error('oops!');
      wrapper.findComponent(ActionBtn).vm.$emit('error', error);

      await nextTick();

      expect(createAlert).toHaveBeenCalledWith({
        message: 'Error enabling deploy key',
        captureError: true,
        error,
      });
    });

    it('shows the edit link', async () => {
      await createComponent({ deployKey });
      expect(findEditLink().exists()).toBe(true);
      expect(findEditLink().findByTestId('pencil-icon').exists()).toBe(true);
    });

    describe('when the key is enabled', () => {
      beforeEach(async () => {
        currentScopeMock.mockReturnValue('enabledKeys');
        await createComponent({ deployKey });
        await waitForPromises();
      });

      it('shows the disable button', () => {
        expect(findDisableButton().exists()).toBe(true);
        expect(findDisableButton().findByTestId('cancel-icon').exists()).toBe(true);
      });
    });
  });
});
