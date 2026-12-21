import {
  GlBadge,
  GlDisclosureDropdown,
  GlDisclosureDropdownItem,
  GlLoadingIcon,
  GlTable,
} from '@gitlab/ui';
import { RouterLinkStub } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { getTableHeaderLabel } from 'helpers/gl_table_helper';
import { useFakeDate } from 'helpers/fake_date';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import deleteVersionMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/delete_version.mutation.graphql';
import getArtifactVersionsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_versions.query.graphql';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import DeleteConfirmationModal from 'ee/packages_and_registries/artifact_registry/repositories/components/delete_confirmation_modal.vue';
import PullCommandDrawer from 'ee/packages_and_registries/artifact_registry/repositories/versions/pull_command_drawer.vue';
import SourceBlock from 'ee/packages_and_registries/artifact_registry/repositories/versions/source_block.vue';
import VersionsTable from 'ee/packages_and_registries/artifact_registry/repositories/versions/versions_table.vue';
import {
  SELECTION_TYPE_MATCHING,
  emptySelection,
} from 'ee/packages_and_registries/artifact_registry/repositories/versions/bulk_delete';
import { VERSION_DETAIL_ROUTE_NAME } from 'ee/packages_and_registries/artifact_registry/constants';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import UserAvatarImage from '~/vue_shared/components/user_avatar/user_avatar_image.vue';
import {
  CLIENT_BASE_URL,
  ORGANIZATION_GID,
  SLUG,
  REPOSITORY_ID,
  mockAttributedVersions,
  mockDeleteVersionResponse,
  mockDeniedRepositoryPermissions,
  mockRepository,
  mockRepositoryArtifacts,
  mockRepositoryPermissions,
  mockDebianVersions,
  mockRpmVersions,
  mockVersionPage,
  mockVersions,
} from '../../mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

const MAVEN_PACKAGE = mockRepositoryArtifacts('MAVEN').package;

const NPM_PACKAGE = mockRepositoryArtifacts('NPM').package;

const DEBIAN_PACKAGE = mockRepositoryArtifacts('DEBIAN').package;
const RPM_PACKAGE = mockRepositoryArtifacts('RPM').package;

const DEFAULT_SORT = { sortBy: 'createdAt', sortDesc: true };

describe('ArtifactRegistryVersionsTable', () => {
  let wrapper;
  let mockApollo;

  const mockToast = { show: jest.fn() };

  useFakeDate(2026, 6, 15);

  const findHeaders = () => wrapper.findAll('th').wrappers.map((th) => getTableHeaderLabel(th));
  const findVersionCells = () =>
    wrapper.findAllByTestId('version-name').wrappers.map((cell) => cell.text());
  const findCellsBy = (testId) =>
    wrapper.findAllByTestId(testId).wrappers.map((cell) => cell.text());
  const findPublishedCells = () => wrapper.findAllComponents(TimeAgoTooltip);
  const findMenus = () => wrapper.findAllByTestId('version-actions');
  const findPullCommandItems = () => wrapper.findAllByTestId('view-pull-command');
  const findDeleteItems = () => wrapper.findAllByTestId('delete-version');
  const findMenuComponents = () => wrapper.findAllComponents(GlDisclosureDropdown);
  const findDeleteItemComponents = () =>
    findDeleteItems().wrappers.map((item) => item.findComponent(GlDisclosureDropdownItem));
  const findDrawer = () => wrapper.findComponent(PullCommandDrawer);
  const findDeleteModal = () => wrapper.findComponent(DeleteConfirmationModal);

  // The panel is in the DOM whether or not the menu is open, so the toggle has to be driven
  // first for the click to be the one a user can actually make.
  const openPullCommandFor = async (index) => {
    await findMenus().at(index).find('button[aria-expanded]').trigger('click');

    findPullCommandItems().at(index).find('button').trigger('click');
    await nextTick();
  };

  const findCloseButton = () => wrapper.find('.gl-drawer-close-button');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);

  const createComponent = ({
    versions = mockVersions,
    sort = DEFAULT_SORT,
    handlers = [],
    permissions = mockRepositoryPermissions(),
    provide = {},
    ...props
  } = {}) => {
    mockApollo = createMockApollo(
      handlers,
      {},
      {
        typePolicies: { ...globalTypePolicies, ...typePolicies },
      },
    );

    wrapper = mountExtended(VersionsTable, {
      propsData: {
        versions,
        format: 'MAVEN',
        artifact: MAVEN_PACKAGE,
        name: mockRepository.name,
        sort,
        permissions,
        ...props,
      },
      provide: { slug: SLUG, clientBaseUrl: CLIENT_BASE_URL, ...provide },
      stubs: {
        MountingPortal: { name: 'MountingPortalStub', template: '<div><slot /></div>' },
        RouterLink: RouterLinkStub,
      },
      apolloProvider: mockApollo,
      mocks: { $toast: mockToast, $route: { path: '/repo/artifact' } },
    });
  };

  const findVersionRoutes = () =>
    wrapper.findAllComponents(RouterLinkStub).wrappers.map((link) => link.props('to'));

  it('renders the columns an Artifact Registry version can fill', () => {
    createComponent();

    expect(findHeaders()).toEqual(['Version', 'Size', 'Published', 'Source', 'Actions']);
  });

  it('renders the version string of every row, in the order it was given', () => {
    createComponent();

    expect(findVersionCells()).toEqual(['3.2.1', '2.0.0']);
  });

  it('links every row to the version it names, under its artifact and repository', () => {
    createComponent();

    expect(findVersionRoutes()).toEqual(
      mockVersions.map((version) => ({
        name: VERSION_DETAIL_ROUTE_NAME,
        params: {
          id: mockRepository.name,
          artifactId: MAVEN_PACKAGE.id,
          versionId: version.id,
        },
      })),
    );
  });

  it('renders the publication date as a relative time', () => {
    createComponent();

    expect(findPublishedCells().wrappers.map((cell) => cell.props('time'))).toEqual([
      '2026-06-10T00:00:00Z',
      '2026-04-02T00:00:00Z',
    ]);
  });

  describe('the selection column', () => {
    const [firstVersion, secondVersion] = mockVersions;

    const findPageCheckbox = () => wrapper.findByTestId('select-page');
    const findStackedPageSelection = () => wrapper.findByTestId('stacked-page-selection');
    const findStackedPageCheckbox = () => wrapper.findByTestId('select-page-stacked');
    const findRowCheckboxes = () => wrapper.findAllByTestId('select-version');

    const selectionOf = (entries, type) => ({ ...emptySelection('packages'), entries, type });

    describe('when the viewer cannot bulk delete', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders no checkbox', () => {
        expect(findPageCheckbox().exists()).toBe(false);
        expect(findStackedPageSelection().exists()).toBe(false);
        expect(findRowCheckboxes()).toHaveLength(0);
      });
    });

    describe('when the viewer can bulk delete', () => {
      beforeEach(() => {
        createComponent({ selection: selectionOf([firstVersion]) });
      });

      it('names each row checkbox after its version, and the header one after the page', () => {
        expect(findRowCheckboxes().wrappers.map((box) => box.attributes('aria-label'))).toEqual([
          'Select version 3.2.1',
          'Select version 2.0.0',
        ]);
        expect(findPageCheckbox().attributes('aria-label')).toBe(
          'Select all versions on this page',
        );
      });

      it('checks the rows in the selection, and marks the header partial', () => {
        expect(findRowCheckboxes().wrappers.map((box) => box.element.checked)).toEqual([
          true,
          false,
        ]);
        expect(findPageCheckbox().element.indeterminate).toBe(true);
      });

      it('reports a row checkbox change with its row', async () => {
        await findRowCheckboxes().at(1).setChecked(true);

        expect(wrapper.emitted('toggle-row')).toEqual([[{ row: secondVersion, checked: true }]]);
      });

      it('reports a header checkbox change', async () => {
        await findPageCheckbox().setChecked(true);

        expect(wrapper.emitted('toggle-all')).toEqual([[true]]);
      });

      it('reports unchecking a row', async () => {
        await findRowCheckboxes().at(0).setChecked(false);

        expect(wrapper.emitted('toggle-row')).toEqual([[{ row: firstVersion, checked: false }]]);
      });
    });

    it('disables both page checkboxes while a read is in flight, so neither can select hidden rows', () => {
      createComponent({ selection: selectionOf([]), isLoading: true });

      expect(findPageCheckbox().element.disabled).toBe(true);
      expect(findStackedPageCheckbox().element.disabled).toBe(true);
    });

    it('names the column for assistive technology', () => {
      createComponent({ selection: selectionOf([]) });

      expect(wrapper.find('th .gl-sr-only').text()).toBe('Select');
    });

    it('names a row checkbox after its version as written', () => {
      createComponent({
        versions: [{ ...firstVersion, version: '1.0.0+a&b' }],
        selection: selectionOf([]),
      });

      expect(findRowCheckboxes().at(0).attributes('aria-label')).toBe('Select version 1.0.0+a&b');
    });

    describe('when every rendered row is in the selection', () => {
      beforeEach(() => {
        createComponent({ selection: selectionOf(mockVersions, SELECTION_TYPE_MATCHING) });
      });

      it('checks the header and reports unchecking it', async () => {
        expect(findPageCheckbox().element.checked).toBe(true);
        expect(findPageCheckbox().element.indeterminate).toBe(false);

        await findPageCheckbox().setChecked(false);

        expect(wrapper.emitted('toggle-all')).toEqual([[false]]);
      });

      it('checks the page checkbox above the stacked table too', () => {
        expect(findStackedPageCheckbox().element.checked).toBe(true);
        expect(findStackedPageCheckbox().element.indeterminate).toBe(false);
      });
    });

    it('leaves unchecked a rendered row the matching selection does not hold, such as one published after the read', () => {
      createComponent({ selection: selectionOf([secondVersion], SELECTION_TYPE_MATCHING) });

      expect(findRowCheckboxes().wrappers.map((box) => box.element.checked)).toEqual([false, true]);
    });

    // The stacked table hides its header row, so a narrow panel selects the page from above it.
    describe('the page checkbox above the stacked table', () => {
      beforeEach(() => {
        createComponent({ selection: selectionOf([firstVersion]) });
      });

      it('reads Select all and names the page', () => {
        expect(findStackedPageSelection().text()).toBe('Select all');
        expect(findStackedPageCheckbox().attributes('aria-label')).toBe(
          'Select all versions on this page',
        );
      });

      it('hides from the md container width up, where the header checkbox shows', () => {
        expect(findStackedPageSelection().classes()).toContain('@md:gl-hidden');
      });

      it('marks a partly selected page partial', () => {
        expect(findStackedPageCheckbox().element.checked).toBe(false);
        expect(findStackedPageCheckbox().element.indeterminate).toBe(true);
      });

      it('reports a change as the header checkbox does', async () => {
        await findStackedPageCheckbox().setChecked(true);

        expect(wrapper.emitted('toggle-all')).toEqual([[true]]);
      });
    });
  });

  describe('when a column is hidden', () => {
    it('omits it from the table', () => {
      createComponent({ hiddenColumns: ['source'] });

      expect(findHeaders()).toEqual(['Version', 'Size', 'Published', 'Actions']);
    });
  });

  it('renders the headers with no rows for a version-less package', () => {
    createComponent({ versions: [] });

    expect(findHeaders()).toEqual(['Version', 'Size', 'Published', 'Source', 'Actions']);
    expect(findVersionCells()).toEqual([]);
  });

  describe('the Tags column', () => {
    const findRow = (row) => wrapper.findAll('tbody tr').at(row);
    const findTagsIn = (row) =>
      findRow(row)
        .findAllComponents(GlBadge)
        .wrappers.map((badge) => badge.text());
    const findUntaggedIn = (row) => findRow(row).find('[data-testid="version-untagged"]');

    describe('for an npm package', () => {
      beforeEach(() => createComponent({ format: 'NPM', artifact: NPM_PACKAGE }));

      it('renders it after the Version column', () => {
        expect(findHeaders()).toEqual([
          'Version',
          'Tags',
          'Size',
          'Published',
          'Source',
          'Actions',
        ]);
      });

      it('renders one badge per dist-tag, in the order given', () => {
        expect(findTagsIn(0)).toEqual(['latest', 'stable']);
        expect(findRow(0).findComponent(GlBadge).props('variant')).toBe('info');
        expect(findUntaggedIn(0).exists()).toBe(false);
      });

      it('reads a version with no dist-tag as untagged', () => {
        expect(findTagsIn(1)).toEqual([]);
        expect(findUntaggedIn(1).text()).toBe('untagged');
      });
    });

    describe('for an npm package on a remote repository', () => {
      beforeEach(() => createComponent({ format: 'NPM', artifact: NPM_PACKAGE, kind: 'REMOTE' }));

      it('keeps the column and the dist-tags a remote row does carry', () => {
        expect(findHeaders()).toContain('Tags');
        expect(findTagsIn(0)).toEqual(['latest', 'stable']);
      });

      it('claims nothing about a version that lists no dist-tag', () => {
        expect(findTagsIn(1)).toEqual([]);
        expect(findUntaggedIn(1).exists()).toBe(false);
      });
    });

    describe('when hidden', () => {
      beforeEach(() => {
        createComponent({ format: 'NPM', artifact: NPM_PACKAGE, hiddenColumns: ['tags'] });
      });

      it('is omitted', () => {
        expect(findHeaders()).toEqual(['Version', 'Size', 'Published', 'Source', 'Actions']);
        expect(wrapper.findAllComponents(GlBadge)).toHaveLength(0);
      });
    });

    it('never renders for a Maven package, which has no tags', () => {
      createComponent();

      expect(findHeaders()).not.toContain('Tags');
      expect(wrapper.findAllComponents(GlBadge)).toHaveLength(0);
    });
  });

  describe('for an RPM package', () => {
    const createRpmComponent = (props = {}) =>
      createComponent({
        format: 'RPM',
        artifact: RPM_PACKAGE,
        versions: mockRpmVersions,
        ...props,
      });

    beforeEach(() => createRpmComponent());

    describe('when a row is a source build', () => {
      beforeEach(() =>
        createRpmComponent({
          versions: [{ ...mockRpmVersions[0], architecture: 'src' }, mockRpmVersions[1]],
        }),
      );

      it('hands the drawer a download command for it', async () => {
        await openPullCommandFor(0);

        expect(wrapper.text()).toContain(
          "sudo dnf download --srpm 'payment-agent-2:4.1.0-1.el9.src'",
        );
      });
    });

    it('renders Release and Architecture after the Version column, and no Tags column', () => {
      expect(findHeaders()).toEqual([
        'Version',
        'Release',
        'Architecture',
        'Size',
        'Published',
        'Source',
        'Actions',
      ]);
    });

    it('prefixes the epoch to the version only for a build that declares one', () => {
      expect(findVersionCells()).toEqual(['2:4.1.0', '4.0.2']);
    });

    it('renders the release and architecture of every build', () => {
      expect(findCellsBy('version-release')).toEqual(['1.el9', '3.el9']);
      expect(findCellsBy('version-architecture')).toEqual(['x86_64', 'noarch']);
    });

    it('hands the drawer the epoch, release and architecture of the row it was asked from', async () => {
      await openPullCommandFor(0);

      expect(findDrawer().props()).toMatchObject({
        format: 'RPM',
        version: '4.1.0',
        epoch: 2,
        release: '1.el9',
        architecture: 'x86_64',
      });
      expect(wrapper.text()).toContain("sudo dnf install 'payment-agent-2:4.1.0-1.el9.x86_64'");
    });

    it('names each row by its full build, since one version can list several builds', () => {
      expect(findMenus().at(0).text()).toContain('More actions for 2:4.1.0-1.el9.x86_64');
      expect(findMenus().at(1).text()).toContain('More actions for 4.0.2-3.el9.noarch');
    });

    it('names the full build, and no files, in the delete confirmation', async () => {
      await findMenus().at(0).find('button[aria-expanded]').trigger('click');
      findDeleteItems().at(0).find('button').trigger('click');
      await nextTick();

      expect(findDeleteModal().props()).toMatchObject({
        name: '2:4.1.0-1.el9.x86_64',
        body: 'This action permanently deletes version %{name}. This action cannot be undone.',
      });
    });

    it('names each version link by its full build, so builds of one version link apart', () => {
      expect(
        wrapper
          .findAllByTestId('version-name')
          .wrappers.map((link) => link.attributes('aria-label')),
      ).toEqual(['2:4.1.0-1.el9.x86_64', '4.0.2-3.el9.noarch']);
    });

    it('says the Version sort ignores epoch and release', () => {
      const hint =
        'Sorts alphabetically by version, ignoring epoch and release. Ascending puts 1.10.0 before 1.9.0.';

      expect(wrapper.findByTestId('version-sort-hint').attributes('title')).toBe(hint);
      expect(wrapper.findByTestId('version-sort-hint').attributes('aria-label')).toBe(hint);
    });
  });

  it('names no files in the delete confirmation for a Go version, which has no file rows', async () => {
    createComponent({ format: 'GO' });

    await findMenus().at(0).find('button[aria-expanded]').trigger('click');
    findDeleteItems().at(0).find('button').trigger('click');
    await nextTick();

    expect(findDeleteModal().props('body')).toBe(
      'This action permanently deletes version %{name}. This action cannot be undone.',
    );
  });

  describe('for a Debian package', () => {
    const createDebianComponent = (props = {}) =>
      createComponent({
        format: 'DEBIAN',
        artifact: DEBIAN_PACKAGE,
        versions: mockDebianVersions,
        ...props,
      });

    beforeEach(() => createDebianComponent());

    describe('when Component is hidden', () => {
      beforeEach(() => createDebianComponent({ hiddenColumns: ['component'] }));

      it('omits it from the table', () => {
        expect(findHeaders()).toEqual([
          'Version',
          'Suite',
          'Architecture',
          'Size',
          'Published',
          'Source',
          'Actions',
        ]);
      });
    });

    it('renders Suite, Component and Architecture after the Version column, and no Tags column', () => {
      expect(findHeaders()).toEqual([
        'Version',
        'Suite',
        'Component',
        'Architecture',
        'Size',
        'Published',
        'Source',
        'Actions',
      ]);
      expect(wrapper.findAllComponents(GlBadge)).toHaveLength(0);
    });

    it('renders the suite, component and architecture of every build', () => {
      expect(findVersionCells()).toEqual(['4.1.0', '4.1.0']);
      expect(findCellsBy('version-suite')).toEqual(['bookworm', 'bookworm']);
      expect(findCellsBy('version-component')).toEqual(['main', 'main']);
      expect(findCellsBy('version-architecture')).toEqual(['amd64', 'arm64']);
    });

    it('names each row by its suite and architecture, since one version can list several builds', () => {
      expect(findMenus().at(0).text()).toContain('More actions for 4.1.0 (bookworm, amd64)');
      expect(findMenus().at(1).text()).toContain('More actions for 4.1.0 (bookworm, arm64)');
    });

    it('names the build, and no files, in the delete confirmation', async () => {
      await findMenus().at(1).find('button[aria-expanded]').trigger('click');
      findDeleteItems().at(1).find('button').trigger('click');
      await nextTick();

      expect(findDeleteModal().props()).toMatchObject({
        name: '4.1.0 (bookworm, arm64)',
        body: 'This action permanently deletes version %{name}. This action cannot be undone.',
      });
    });

    it('hands the drawer the suite and architecture of the row it was asked from', async () => {
      await openPullCommandFor(1);

      expect(findDrawer().props()).toMatchObject({
        format: 'DEBIAN',
        version: '4.1.0',
        suite: 'bookworm',
        architecture: 'arm64',
      });
      expect(wrapper.text()).toContain("sudo apt install 'payment-agent:arm64=4.1.0'");
    });
  });

  describe('the Size column', () => {
    const findSizeIn = (row) =>
      wrapper.findAll('tbody tr').at(row).find('[data-testid="version-size"]');

    beforeEach(() => createComponent());

    it('renders the size as a human-readable byte count', () => {
      expect(findSizeIn(0).text()).toBe('15.64 MiB');
    });

    it('renders nothing for a version with no size', () => {
      expect(findSizeIn(1).exists()).toBe(false);
    });

    describe('when hidden', () => {
      beforeEach(() => createComponent({ hiddenColumns: ['sizeBytes'] }));

      it('is omitted from the table', () => {
        expect(findHeaders()).toEqual(['Version', 'Published', 'Source', 'Actions']);
        expect(wrapper.findAllByTestId('version-size')).toHaveLength(0);
      });
    });
  });

  describe('the Source column', () => {
    const findSourceBlocks = () => wrapper.findAllComponents(SourceBlock);

    beforeEach(() => {
      createComponent({ versions: mockAttributedVersions });
    });

    it('renders the source block for each version, without the publisher avatar', () => {
      expect(findSourceBlocks().wrappers.map((block) => block.props())).toEqual(
        mockAttributedVersions.map((record) => ({ record, showAvatar: false })),
      );
      expect(wrapper.findComponent(UserAvatarImage).exists()).toBe(false);
    });

    it('leaves the cell empty, not unknown, for a version carrying no attribution', () => {
      const cells = wrapper.findAll('tbody tr').at(4).findAll('td');

      expect(cells.at(findHeaders().indexOf('Source')).text()).toBe('');
      expect(wrapper.text()).not.toContain('Unknown');
    });
  });

  describe('the row actions menu', () => {
    beforeEach(() => createComponent());

    it('gives every row a menu offering the pull command', () => {
      expect(findMenus()).toHaveLength(2);
      expect(findPullCommandItems().at(0).text()).toBe('View pull command');
    });

    it('names the version each menu belongs to, because its toggle renders as an icon', () => {
      expect(findMenus().at(0).text()).toContain('More actions for 3.2.1');
    });
  });

  describe('the pull command drawer', () => {
    beforeEach(() => createComponent());

    it('stays closed until a row asks for it', () => {
      expect(findDrawer().props('open')).toBe(false);
    });

    it('opens against the row it was asked from', async () => {
      await openPullCommandFor(1);

      expect(findDrawer().props()).toMatchObject({
        open: true,
        format: 'MAVEN',
        artifact: MAVEN_PACKAGE,
        version: '2.0.0',
        tags: [],
      });
    });

    it('hands the drawer the dist-tags of the row it was asked from', async () => {
      await openPullCommandFor(0);

      expect(findDrawer().props('tags')).toEqual(['latest', 'stable']);
    });

    it('renders that row command through the shell, not only into its props', async () => {
      await openPullCommandFor(1);

      expect(wrapper.text()).toContain("-Dversion='2.0.0'");
    });

    it('reopens against a different row rather than keeping the first', async () => {
      await openPullCommandFor(1);
      await openPullCommandFor(0);

      expect(findDrawer().props('version')).toBe('3.2.1');
    });

    it('closes from the drawer close button, taking the rendered command with it', async () => {
      await openPullCommandFor(0);

      await findCloseButton().trigger('click');

      expect(findDrawer().props('open')).toBe(false);
      expect(wrapper.text()).not.toContain("-Dversion='3.2.1'");
    });

    it('renders one drawer for the table rather than one per row', () => {
      expect(wrapper.findAllComponents(PullCommandDrawer)).toHaveLength(1);
    });
  });
  describe('sorting', () => {
    const FIELD_KEYS = ['version', 'sizeBytes', 'createdAt', 'source', 'actions'];

    const findHeaderCells = () => wrapper.findAllByRole('columnheader');
    const findSortStates = () =>
      Object.fromEntries(
        findHeaderCells().wrappers.map((header, index) => [
          FIELD_KEYS[index],
          header.attributes('aria-sort'),
        ]),
      );
    const clickHeader = (key) => findHeaderCells().at(FIELD_KEYS.indexOf(key)).trigger('click');
    const findSortHint = () => wrapper.findByTestId('version-sort-hint');

    it.each([
      [false, 'ascending'],
      [true, 'descending'],
    ])('exposes the active column, reading a sortDesc of %s as %s', (sortDesc, ariaSort) => {
      createComponent({ sort: { sortBy: 'version', sortDesc } });

      expect(findSortStates()).toEqual({
        version: ariaSort,
        sizeBytes: undefined,
        createdAt: 'none',
        source: undefined,
        actions: undefined,
      });
    });

    describe.each(['version', 'createdAt'])('when the %s header is clicked', (key) => {
      beforeEach(async () => {
        createComponent();

        await clickHeader(key);
      });

      it('asks for the column ascending, leaving the row order alone', () => {
        expect(wrapper.emitted('sort-changed')).toEqual([[{ sortBy: key, sortDesc: false }]]);
        expect(findVersionCells()).toEqual(mockVersions.map(({ version }) => version));
      });
    });

    describe('when the header of the active column is clicked', () => {
      beforeEach(() => {
        createComponent();
      });

      it('reverses the direction', async () => {
        await clickHeader('createdAt');

        expect(wrapper.emitted('sort-changed')).toEqual([
          [{ sortBy: 'createdAt', sortDesc: false }],
        ]);
      });
    });

    it('follows a sort it did not ask for, so an externally applied sort reaches the header', async () => {
      createComponent({ sort: { sortBy: 'version', sortDesc: false } });

      expect(findSortStates()).toMatchObject({ version: 'ascending', createdAt: 'none' });

      wrapper.setProps({ sort: { sortBy: 'createdAt', sortDesc: true } });
      await nextTick();

      expect(findSortStates()).toMatchObject({ version: 'none', createdAt: 'descending' });
    });

    describe('when the sort it asked for comes back down', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not remount', async () => {
        const tableBefore = wrapper.findComponent(GlTable).vm;

        await clickHeader('version');
        wrapper.setProps({ sort: { sortBy: 'version', sortDesc: false } });
        await nextTick();

        expect(wrapper.findComponent(GlTable).vm).toBe(tableBefore);
        expect(findSortStates()).toMatchObject({ version: 'ascending' });
      });
    });

    // A tooltip alone never reaches a screen reader, so the same sentence is the icon's
    // accessible name.
    it('names the Version sort as alphabetical, so its order is not read as version precedence', () => {
      createComponent();

      const hint =
        'Sorts alphabetically, not by version order. Ascending puts 1.10.0 before 1.9.0.';

      expect(findSortHint().attributes('title')).toBe(hint);
      expect(findSortHint().attributes('aria-label')).toBe(hint);
      expect(findSortHint().attributes('aria-hidden')).toBeUndefined();
    });
  });
  describe('when a re-read for a new sort or page is in flight', () => {
    beforeEach(() => createComponent({ isLoading: true }));

    it('marks the table busy, so the rows it still renders are not read as the new order', () => {
      expect(wrapper.find('table').attributes('aria-busy')).toBe('true');
    });

    it('renders a loading affordance over the rows it keeps', () => {
      expect(findLoadingIcon().exists()).toBe(true);
    });
  });

  describe('when no read is in flight', () => {
    beforeEach(() => createComponent());

    it('leaves the table unbusy and renders no loading affordance', () => {
      expect(wrapper.find('table').attributes('aria-busy')).toBe('false');
      expect(findLoadingIcon().exists()).toBe(false);
    });
  });

  describe('deleting a version', () => {
    const version = mockVersions[0];

    let deleteHandler;
    let versionsHandler;

    const versionsResponse = (versions = mockVersionPage) => ({
      data: {
        organization: {
          __typename: 'Organization',
          id: ORGANIZATION_GID,
          artifactCentralRepository: {
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name: mockRepository.name,
            format: 'MAVEN',
            package: {
              __typename: 'ArtifactCentralMavenPackage',
              id: MAVEN_PACKAGE.id,
              versions,
            },
          },
        },
      },
    });

    // Keep a list query active so a refetch by the table would reach the handler.
    const watchVersionsQuery = () => {
      mockApollo.defaultClient
        .watchQuery({
          query: getArtifactVersionsQuery,
          variables: {
            organizationId: ORGANIZATION_GID,
            name: mockRepository.name,
            artifactId: MAVEN_PACKAGE.id,
            first: 20,
          },
        })
        .subscribe(() => {});

      return waitForPromises();
    };

    const openDeleteFor = async (index) => {
      await findMenus().at(index).find('button[aria-expanded]').trigger('click');

      findDeleteItems().at(index).find('button').trigger('click');
      await nextTick();
    };

    const confirmDeletion = async () => {
      findDeleteModal().vm.$emit('confirm', findDeleteModal().props('target'));
      await waitForPromises();
    };

    beforeEach(() => {
      deleteHandler = jest.fn().mockResolvedValue(mockDeleteVersionResponse());
      versionsHandler = jest.fn().mockResolvedValue(versionsResponse());
      createComponent({
        handlers: [
          [deleteVersionMutation, deleteHandler],
          [getArtifactVersionsQuery, versionsHandler],
        ],
      });
    });

    it('offers a delete item on every row, marked destructive', () => {
      expect(findDeleteItemComponents()).toHaveLength(2);
      expect(findDeleteItemComponents()[0].props('item')).toMatchObject({
        text: 'Delete version',
        variant: 'danger',
      });
    });

    it('starts with the confirmation closed', () => {
      expect(findDeleteModal().props('target')).toBeNull();
    });

    describe('when a row is chosen', () => {
      beforeEach(async () => {
        await openDeleteFor(1);
      });

      it('opens the confirmation on that row and sends nothing', () => {
        expect(findDeleteModal().props()).toMatchObject({
          target: mockVersions[1],
          title: 'Delete version?',
          name: '2.0.0',
          actionText: 'Delete version',
        });
        expect(deleteHandler).not.toHaveBeenCalled();
      });

      it('spells out what the delete does, naming that version', () => {
        expect(findDeleteModal().props()).toMatchObject({
          body: 'This action permanently deletes version %{name} and all of its files. This action cannot be undone.',
          name: '2.0.0',
        });
      });

      describe('when the confirmation reports it was dismissed', () => {
        it('closes again', async () => {
          findDeleteModal().vm.$emit('change', null);
          await nextTick();

          expect(findDeleteModal().props('target')).toBeNull();
          expect(deleteHandler).not.toHaveBeenCalled();
        });
      });

      describe('when the modal reopens on another row', () => {
        it('names the newly chosen row', async () => {
          findDeleteModal().vm.$emit('change', null);
          await nextTick();
          await openDeleteFor(0);

          expect(findDeleteModal().props('name')).toBe(version.version);
        });
      });
    });

    describe('when the confirmation is accepted', () => {
      beforeEach(async () => {
        await watchVersionsQuery();
        await openDeleteFor(0);
        await confirmDeletion();
      });

      it('addresses the version by id within its repository', () => {
        expect(deleteHandler).toHaveBeenCalledTimes(1);
        expect(deleteHandler).toHaveBeenCalledWith({
          input: { name: mockRepository.name, id: version.id },
        });
      });

      it('notifies the page of the accepted delete and leaves the re-read to it', () => {
        expect(wrapper.emitted('delete-accepted') ?? []).toHaveLength(1);
        expect(versionsHandler).toHaveBeenCalledTimes(1);
      });

      it('reports the delete as scheduled rather than done', () => {
        expect(mockToast.show).toHaveBeenCalledWith('Version successfully scheduled for deletion.');
      });

      it('raises no alert', () => {
        expect(createAlert).not.toHaveBeenCalled();
      });

      it('releases the row once the request settles', () => {
        expect(findMenuComponents().at(0).props('loading')).toBe(false);
      });
    });

    describe('when the delete is refused', () => {
      beforeEach(async () => {
        deleteHandler.mockResolvedValue(
          mockDeleteVersionResponse({ errors: ['Version not found.'] }),
        );
        await watchVersionsQuery();

        await openDeleteFor(0);
        await confirmDeletion();
      });

      it('surfaces the refusal and claims nothing', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Version not found.' });
        expect(mockToast.show).not.toHaveBeenCalled();
        expect(wrapper.emitted('delete-accepted')).toBeUndefined();
      });

      it('releases the row rather than leaving it pending', () => {
        expect(findMenuComponents().at(0).props('loading')).toBe(false);
      });

      it('accepts a new request for the same row', async () => {
        await openDeleteFor(0);
        await confirmDeletion();

        expect(deleteHandler).toHaveBeenCalledTimes(2);
      });
    });

    describe('when it is confirmed twice while the first is in flight', () => {
      let release;

      beforeEach(async () => {
        deleteHandler.mockReturnValue(
          new Promise((resolve) => {
            release = () => resolve(mockDeleteVersionResponse());
          }),
        );
        await watchVersionsQuery();

        await openDeleteFor(0);
        findDeleteModal().vm.$emit('confirm', version);
        findDeleteModal().vm.$emit('confirm', version);
        await nextTick();
      });

      it('sends one mutation', () => {
        expect(deleteHandler).toHaveBeenCalledTimes(1);
      });

      it('notifies the same artifact after a page change during the mutation', async () => {
        wrapper.vm.$route = { path: '/repo/artifact', query: { after: 'next' } };
        release();
        await waitForPromises();

        expect(wrapper.emitted('delete-accepted')).toHaveLength(1);
      });

      it('does not notify a different package after navigation', async () => {
        wrapper.vm.$route = { path: '/repo/another-package' };
        release();
        await waitForPromises();

        expect(wrapper.emitted('delete-accepted')).toBeUndefined();
      });

      it('marks only the row being deleted as pending', () => {
        expect(findMenuComponents().at(0).props('loading')).toBe(true);
        expect(findMenuComponents().at(1).props('loading')).toBe(false);
      });

      it('releases the row once the request settles', async () => {
        release();
        await waitForPromises();

        expect(findMenuComponents().at(0).props('loading')).toBe(false);
      });
    });
  });

  describe('the artifact delete verdict', () => {
    describe('when it allows', () => {
      beforeEach(() => createComponent({ permissions: mockRepositoryPermissions() }));

      it('offers the delete item on every row', () => {
        expect(findDeleteItems()).toHaveLength(2);
      });
    });

    describe('when it denies', () => {
      beforeEach(() => createComponent({ permissions: mockDeniedRepositoryPermissions() }));

      it('offers the delete item on no row', () => {
        expect(findDeleteItems()).toHaveLength(0);
      });

      it('keeps every row menu and its pull command, which no verdict gates', () => {
        expect(findMenuComponents()).toHaveLength(2);
        expect(findPullCommandItems()).toHaveLength(2);
      });

      it('keeps the confirmation closed rather than unmounting it', () => {
        expect(findDeleteModal().props('target')).toBeNull();
      });
    });

    describe('when it allows but the registry is suspended', () => {
      beforeEach(() =>
        createComponent({ provide: { isRegistryReadOnly: true, isRegistryDeleteBlocked: true } }),
      );

      it('offers the delete item on no row, and keeps every row menu', () => {
        expect(findDeleteItems()).toHaveLength(0);
        expect(findMenuComponents()).toHaveLength(2);
      });
    });

    describe('when it allows and the registry is read-only but serves deletes', () => {
      beforeEach(() => createComponent({ provide: { isRegistryReadOnly: true } }));

      it('offers the delete item on every row', () => {
        expect(findDeleteItems()).toHaveLength(2);
      });
    });

    describe('when the read carrying it has not answered', () => {
      beforeEach(() => createComponent({ permissions: null }));

      it('offers the delete item on no row, so nothing is offered optimistically', () => {
        expect(findDeleteItems()).toHaveLength(0);
      });
    });

    describe('when the artifact delete action alone denies', () => {
      beforeEach(() =>
        createComponent({ permissions: mockRepositoryPermissions({ deleteArtifact: false }) }),
      );

      it('offers the delete item on no row, because that action answers it', () => {
        expect(findDeleteItems()).toHaveLength(0);
      });
    });

    describe('when the artifact delete action alone allows', () => {
      beforeEach(() =>
        createComponent({ permissions: mockDeniedRepositoryPermissions({ deleteArtifact: true }) }),
      );

      it('offers the delete item on every row, because that action answers it', () => {
        expect(findDeleteItems()).toHaveLength(2);
      });
    });
  });
});
