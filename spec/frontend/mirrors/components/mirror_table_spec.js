import { GlTable, GlAlert, GlBadge } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import MirrorTable from '~/mirrors/components/mirror_table.vue';
import MirrorActions from '~/mirrors/components/mirror_actions.vue';
import { deleteRemoteMirror, syncRemoteMirror, updateRemoteMirror } from '~/api/remote_mirrors_api';
import { PROJECT_ID, createMirror } from './mock_data';

jest.mock('~/api/remote_mirrors_api');

describe('MirrorTable', () => {
  let wrapper;

  const createComponent = ({
    mirrors = [
      createMirror({ id: 1 }),
      createMirror({ id: 2, url: 'https://example.com/mirror2.git' }),
    ],
    settingsEnabled = true,
    repositoryMirrorsAvailable = false,
  } = {}) => {
    wrapper = mountExtended(MirrorTable, {
      propsData: {
        initialMirrors: mirrors,
      },
      provide: {
        projectId: PROJECT_ID,
        settingsEnabled,
        repositoryMirrorsAvailable,
      },
    });
  };

  const findTable = () => wrapper.findComponent(GlTable);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findEmptyState = () => wrapper.findByTestId('mirror-table-empty-state');
  const findMirrorActions = () => wrapper.findAllComponents(MirrorActions);
  const findTableRows = () => findTable().findAll('tbody tr');
  const findBranchSettingBadge = () => wrapper.findByTestId('mirror-branches-badge');
  const findDeleteButtons = () => wrapper.findAllByTestId('delete-mirror-button');
  const findSyncButtons = () => wrapper.findAllComponentsByTestId('update-now-button');
  const findDisableButtons = () => wrapper.findAllByTestId('disable-mirror-button');
  const findEnableButtons = () => wrapper.findAllByTestId('enable-mirror-button');
  const findRowContainers = () => wrapper.findAllByTestId('mirrored-repository-row-container');
  const findUrlContent = () => wrapper.findByTestId('mirror-repository-url-content');
  const findLastUpdateAtContent = () => wrapper.findByTestId('mirror-last-update-at-content');
  const findErrorBadge = () => wrapper.findByTestId('mirror-error-badge-content');

  describe('rendering', () => {
    it('renders GlTable with correct items', () => {
      createComponent();

      expect(findTable().exists()).toBe(true);
      expect(findTableRows()).toHaveLength(2);
    });

    describe('when there are no mirrors', () => {
      beforeEach(() => {
        createComponent({ mirrors: [] });
      });

      it('shows empty state', () => {
        expect(findEmptyState().exists()).toBe(true);
        expect(findEmptyState().text()).toBe('There are currently no mirrored repositories.');
      });
    });

    describe('when mirrors exist', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not show empty state', () => {
        expect(findEmptyState().exists()).toBe(false);
      });
    });

    it('does not show alert by default', () => {
      createComponent();

      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('QA element testids', () => {
    it('exposes a row container testid for each rendered row', () => {
      createComponent();

      expect(findRowContainers()).toHaveLength(2);
    });

    it('exposes the URL content with the mirror url as its first text line', () => {
      createComponent({ mirrors: [createMirror()] });

      expect(findUrlContent().exists()).toBe(true);
      expect(findUrlContent().text().split('\n')[0]).toBe('https://example.com/mirror.git');
    });

    it('exposes the last update at content with the timestamp', () => {
      createComponent({ mirrors: [createMirror()] });

      expect(findLastUpdateAtContent().exists()).toBe(true);
      expect(findLastUpdateAtContent().findComponent(TimeAgoTooltip).exists()).toBe(true);
    });

    describe('when there is no update', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror({ lastUpdateAt: null })] });
      });

      it('exposes the last update at content as "Never"', () => {
        expect(findLastUpdateAtContent().text()).toBe('Never');
      });
    });

    describe('when lastError is present', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror({ lastError: 'Connection refused' })] });
      });

      it('exposes the error badge testid', () => {
        expect(findErrorBadge().exists()).toBe(true);
        expect(findErrorBadge().text()).toBe('Error');
      });
    });

    describe('when there is no error', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror()] });
      });

      it('does not expose the error badge testid', () => {
        expect(findErrorBadge().exists()).toBe(false);
      });
    });
  });

  describe('mirror URL and direction', () => {
    it('renders mirror URL and "Push" direction for push mirrors', () => {
      createComponent({ mirrors: [createMirror()] });

      expect(wrapper.text()).toContain('https://example.com/mirror.git');
      expect(wrapper.text()).toContain('Push');
    });
  });

  describe('disabled badge', () => {
    describe('when mirror.enabled is false', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror({ enabled: false })] });
      });

      it('shows disabled badge in the status column', () => {
        const statusCell = findTableRows().at(0).findAll('td').at(4);
        const badge = statusCell
          .findAllComponents(GlBadge)
          .wrappers.find((w) => w.props('variant') === 'warning');
        expect(badge).toBeDefined();
        expect(badge.text()).toBe('Disabled');
      });

      it('does not show disabled badge in the URL column', () => {
        const urlCell = findTableRows().at(0).findAll('td').at(0);
        const badge = urlCell
          .findAllComponents(GlBadge)
          .wrappers.find((w) => w.props('variant') === 'warning');
        expect(badge).toBeUndefined();
      });
    });

    describe('when mirror.enabled is true', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror()] });
      });

      it('does not show disabled badge', () => {
        const badge = wrapper
          .findAllComponents(GlBadge)
          .wrappers.find((w) => w.props('variant') === 'warning');
        expect(badge).toBeUndefined();
      });
    });
  });

  describe('error badge', () => {
    describe('when mirror.lastError is present', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror({ lastError: 'Connection refused' })] });
      });

      it('shows error badge with tooltip', () => {
        const badge = wrapper
          .findAllComponents(GlBadge)
          .wrappers.find((w) => w.props('variant') === 'danger');
        expect(badge).toBeDefined();
        expect(badge.text()).toBe('Error');
        expect(badge.attributes('title')).toBe('Connection refused');
      });
    });

    describe('when there is no error', () => {
      beforeEach(() => {
        createComponent({ mirrors: [createMirror()] });
      });

      it('does not show error badge', () => {
        const badge = wrapper
          .findAllComponents(GlBadge)
          .wrappers.find((w) => w.props('variant') === 'danger');
        expect(badge).toBeUndefined();
      });
    });
  });

  describe('mirror branches setting badge', () => {
    describe('when mirrorBranchesSetting is "all"', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [createMirror({ mirrorBranchesSetting: 'all' })],
          repositoryMirrorsAvailable: true,
        });
      });

      it('shows "All branches" badge', () => {
        const badge = findBranchSettingBadge();
        expect(badge.exists()).toBe(true);
        expect(badge.text()).toBe('All branches');
      });
    });

    describe('when mirrorBranchesSetting is "protected"', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [createMirror({ mirrorBranchesSetting: 'protected' })],
          repositoryMirrorsAvailable: true,
        });
      });

      it('shows "All protected branches" badge', () => {
        const badge = findBranchSettingBadge();
        expect(badge.exists()).toBe(true);
        expect(badge.text()).toBe('All protected branches');
      });
    });

    describe('when mirrorBranchesSetting is "regex"', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [
            createMirror({ mirrorBranchesSetting: 'regex', mirrorBranchRegex: 'main|release.*' }),
          ],
          repositoryMirrorsAvailable: true,
        });
      });

      it('shows "Specific branches" badge with regex tooltip', () => {
        const badge = findBranchSettingBadge();
        expect(badge.exists()).toBe(true);
        expect(badge.text()).toBe('Specific branches');
        expect(badge.attributes('title')).toBe('main|release.*');
      });
    });

    describe('when repositoryMirrorsAvailable is false', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [createMirror({ mirrorBranchesSetting: 'all' })],
          repositoryMirrorsAvailable: false,
        });
      });

      it('does not show badge', () => {
        expect(findBranchSettingBadge().exists()).toBe(false);
      });
    });

    describe('when mirrorBranchesSetting is not present', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [createMirror()],
          repositoryMirrorsAvailable: true,
        });
      });

      it('does not show badge', () => {
        expect(findBranchSettingBadge().exists()).toBe(false);
      });
    });
  });

  describe('timestamps', () => {
    it('shows time-ago-tooltip for last update started at and last update at', () => {
      createComponent({ mirrors: [createMirror()] });

      const tooltips = wrapper.findAllComponents(TimeAgoTooltip);
      expect(tooltips).toHaveLength(2);
      expect(tooltips.at(0).props('time')).toBe('2024-01-01T00:00:00Z');
      expect(tooltips.at(1).props('time')).toBe('2024-01-01T00:00:00Z');
    });

    describe('when lastUpdateAt and lastUpdateStartedAt are null', () => {
      beforeEach(() => {
        createComponent({
          mirrors: [createMirror({ lastUpdateAt: null, lastUpdateStartedAt: null })],
        });
      });

      it('shows "Never"', () => {
        expect(wrapper.findAllComponents(TimeAgoTooltip)).toHaveLength(0);
        expect(wrapper.text()).toContain('Never');
      });
    });
  });

  describe('action buttons when settingsEnabled is true', () => {
    it('renders MirrorActions for each mirror row', () => {
      createComponent();

      const actions = findMirrorActions();
      expect(actions).toHaveLength(2);
    });

    it('passes the correct mirror prop to each MirrorActions component', () => {
      const mirrors = [
        createMirror({ id: 1 }),
        createMirror({ id: 2, url: 'https://example.com/mirror2.git' }),
      ];
      createComponent({ mirrors });

      const actions = findMirrorActions();
      expect(actions.at(0).props('mirror')).toMatchObject({ id: 1 });
      expect(actions.at(1).props('mirror')).toMatchObject({ id: 2 });
    });
  });

  describe('action buttons when settingsEnabled is false', () => {
    it('does not render MirrorActions', () => {
      createComponent({ settingsEnabled: false });

      expect(findMirrorActions()).toHaveLength(0);
    });
  });

  describe('onDelete', () => {
    it('removes mirror from list on success', async () => {
      deleteRemoteMirror.mockResolvedValue();
      createComponent();

      findDeleteButtons().at(0).trigger('click');
      await waitForPromises();

      expect(deleteRemoteMirror).toHaveBeenCalledWith(PROJECT_ID, 1);
      expect(findTableRows()).toHaveLength(1);
    });

    it('re-inserts mirror and shows alert on failure', async () => {
      deleteRemoteMirror.mockRejectedValue(new Error('fail'));
      createComponent();

      findDeleteButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().exists()).toBe(true);
      expect(findAlert().text()).toBe('Failed to remove mirror.');
      expect(findTableRows()).toHaveLength(2);
    });
  });

  describe('onSync', () => {
    it('sets updateStatus to started and calls API', async () => {
      syncRemoteMirror.mockResolvedValue();
      createComponent();

      findSyncButtons().at(0).trigger('click');
      await nextTick();

      expect(syncRemoteMirror).toHaveBeenCalledWith(PROJECT_ID, 1);
      expect(findSyncButtons().at(0).props('disabled')).toBe(true);

      await waitForPromises();

      expect(findSyncButtons().at(0).props('disabled')).toBe(true);
    });

    it('reverts updateStatus and shows alert on failure', async () => {
      syncRemoteMirror.mockRejectedValue(new Error('fail'));
      createComponent();

      findSyncButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().exists()).toBe(true);
      expect(findAlert().text()).toBe('Failed to sync mirror.');
      expect(findSyncButtons().at(0).props('disabled')).toBe(false);
    });
  });

  describe('onToggle', () => {
    it('disables mirror and calls API with enabled: false', async () => {
      updateRemoteMirror.mockResolvedValue();
      createComponent({ mirrors: [createMirror({ id: 1 })] });

      findDisableButtons().at(0).trigger('click');
      await waitForPromises();

      expect(updateRemoteMirror).toHaveBeenCalledWith(PROJECT_ID, 1, { enabled: false });
      expect(findDisableButtons()).toHaveLength(0);
      expect(findEnableButtons()).toHaveLength(1);
    });

    it('enables mirror and calls API with enabled: true', async () => {
      updateRemoteMirror.mockResolvedValue();
      createComponent({ mirrors: [createMirror({ id: 1, enabled: false })] });

      findEnableButtons().at(0).trigger('click');
      await waitForPromises();

      expect(updateRemoteMirror).toHaveBeenCalledWith(PROJECT_ID, 1, { enabled: true });
      expect(findEnableButtons()).toHaveLength(0);
      expect(findDisableButtons()).toHaveLength(1);
    });

    it('reverts enabled state and shows alert on disable failure', async () => {
      updateRemoteMirror.mockRejectedValue(new Error('fail'));
      createComponent({ mirrors: [createMirror({ id: 1 })] });

      findDisableButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().text()).toBe('Failed to disable mirror.');
      expect(findDisableButtons()).toHaveLength(1);
    });

    it('reverts enabled state and shows alert on enable failure', async () => {
      updateRemoteMirror.mockRejectedValue(new Error('fail'));
      createComponent({ mirrors: [createMirror({ id: 1, enabled: false })] });

      findEnableButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().text()).toBe('Failed to enable mirror.');
      expect(findEnableButtons()).toHaveLength(1);
    });
  });

  describe('alert dismissal', () => {
    describe('when an alert is shown', () => {
      beforeEach(async () => {
        deleteRemoteMirror.mockRejectedValue(new Error('fail'));
        createComponent();

        findDeleteButtons().at(0).trigger('click');
        await waitForPromises();
      });

      it('shows the alert', () => {
        expect(findAlert().exists()).toBe(true);
      });

      describe('when the alert is dismissed', () => {
        beforeEach(async () => {
          findAlert().vm.$emit('dismiss');
          await nextTick();
        });

        it('hides the alert', () => {
          expect(findAlert().exists()).toBe(false);
        });
      });
    });

    it('replaces previous alert message with new one on subsequent failure', async () => {
      deleteRemoteMirror.mockRejectedValue(new Error('fail'));
      syncRemoteMirror.mockRejectedValue(new Error('fail'));
      createComponent();

      findDeleteButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().text()).toBe('Failed to remove mirror.');

      findSyncButtons().at(0).trigger('click');
      await waitForPromises();

      expect(findAlert().text()).toBe('Failed to sync mirror.');
    });
  });
});
