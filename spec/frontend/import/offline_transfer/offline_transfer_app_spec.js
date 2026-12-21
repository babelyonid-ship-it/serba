import { GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import OfflineTransferApp from '~/import/offline_transfer/app.vue';

describe('OfflineTransferApp', () => {
  let wrapper;

  const EXPORT_PATH = '/import/offline/export';
  const IMPORT_PATH = '/import/offline/import';

  const createComponent = ({ glFeatures = {} } = {}) => {
    wrapper = shallowMountExtended(OfflineTransferApp, {
      propsData: {
        exportPath: EXPORT_PATH,
        importPath: IMPORT_PATH,
      },
      provide: {
        glFeatures: {
          offlineTransferExports: true,
          offlineTransferImports: true,
          ...glFeatures,
        },
      },
      stubs: { GlSprintf },
    });
  };

  const findExportButton = () => wrapper.findByTestId('export-button');
  const findImportButton = () => wrapper.findByTestId('import-button');
  const findLinkByText = (text) =>
    wrapper.findAllComponents(GlLink).wrappers.find((link) => link.text() === text);

  it('renders', () => {
    createComponent();
    expect(wrapper.findByTestId('offline-transfer-subheading').text()).toContain(
      'Migrate groups and projects between GitLab instances that have no network connection between them using cloud-based storage.',
    );
  });

  it.each([
    ['exports and imports', true, true],
    ['only exports', true, false],
    ['only imports', false, true],
  ])('if %s are enabled, renders the expected cards', (_, exportsEnabled, importsEnabled) => {
    createComponent({
      glFeatures: {
        offlineTransferExports: exportsEnabled,
        offlineTransferImports: importsEnabled,
      },
    });

    expect(findExportButton().exists()).toBe(exportsEnabled);
    expect(findImportButton().exists()).toBe(importsEnabled);

    if (exportsEnabled) {
      expect(findExportButton().attributes('href')).toBe(EXPORT_PATH);
    }

    if (importsEnabled) {
      expect(findImportButton().attributes('href')).toBe(IMPORT_PATH);
    }
  });

  describe('documentation', () => {
    beforeEach(() => {
      createComponent();
    });

    it('links to the offline transfer docs in a new tab', () => {
      const link = findLinkByText('Learn more');

      expect(link.props()).toMatchObject({
        href: '/help/user/import/gitlab_instances/offline-transfer-migrations.md',
        target: '_blank',
        showExternalIcon: true,
      });
    });

    it('links to the direct transfer docs in a new tab', () => {
      const link = findLinkByText('Direct transfer');

      expect(link.props()).toMatchObject({
        href: '/help/user/group/import/direct_transfer_migrations.md',
        target: '_blank',
        showExternalIcon: true,
      });
    });
  });
});
