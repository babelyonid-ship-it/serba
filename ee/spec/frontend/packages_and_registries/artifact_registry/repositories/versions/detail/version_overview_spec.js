import { GlCollapsibleListbox, GlLink } from '@gitlab/ui';
import mavenVersionFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_version.query.graphql.json';
import npmVersionFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_version.npm.query.graphql.json';
import goVersionFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_version.go.query.graphql.json';
import rpmVersionFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_version.rpm.query.graphql.json';
import debianVersionFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_version.debian.query.graphql.json';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import SnippetCodeBlock from 'ee/packages_and_registries/artifact_registry/components/snippet_code_block.vue';
import VersionOverview from 'ee/packages_and_registries/artifact_registry/repositories/versions/detail/version_overview.vue';
import { CLIENT_BASE_URL, SLUG } from '../../../mock_data';

const NAME = 'my-repository';

const REPOSITORY_FOR = {
  DEBIAN: debianVersionFixture.data.organization.artifactCentralRepository,
  GO: goVersionFixture.data.organization.artifactCentralRepository,
  MAVEN: mavenVersionFixture.data.organization.artifactCentralRepository,
  NPM: npmVersionFixture.data.organization.artifactCentralRepository,
  RPM: rpmVersionFixture.data.organization.artifactCentralRepository,
};

const MAVEN_DEPENDENCY = `<dependency>
  <groupId>com.example.tools</groupId>
  <artifactId>payment-core</artifactId>
  <version>3.2.1</version>
</dependency>`;

describe('ArtifactRegistryVersionOverview', () => {
  let wrapper;

  const findPanel = () => wrapper.findByTestId('install-panel');
  const findTitle = () => wrapper.findByTestId('crud-title');
  const findSnippet = () => wrapper.findComponent(SnippetCodeBlock);
  const findSelector = () => wrapper.findComponent(GlCollapsibleListbox);
  const findUnavailable = () => wrapper.findByTestId('install-unavailable');
  const findFooter = () => wrapper.findByTestId('crud-footer');
  const findDocLink = () => findFooter().findComponent(GlLink);
  const findChecksumsPanel = () => wrapper.findByTestId('go-checksums-panel');
  const findChecksumRow = (key) => wrapper.findByTestId(`go-checksum-${key}`);
  const findDetailsPanel = () => wrapper.findByTestId('build-details-panel');
  const findDetail = (key) => wrapper.findByTestId(`build-detail-${key}`);
  const findDetailLabel = (key) => findDetail(key).find('[data-testid="checksum-label"]');
  const findDetailValue = (key) => findDetail(key).find('[data-testid="checksum-value"]');

  const createComponent = ({
    format = 'MAVEN',
    artifact = REPOSITORY_FOR[format].package,
    version = REPOSITORY_FOR[format].version,
    provide = {},
  } = {}) => {
    wrapper = mountExtended(VersionOverview, {
      propsData: { format, name: NAME, artifact, version },
      provide: { slug: SLUG, clientBaseUrl: CLIENT_BASE_URL, ...provide },
    });
  };

  const selectTool = (tool) => findSelector().vm.$emit('select', tool);

  describe('the panel it renders', () => {
    beforeEach(() => createComponent());

    it('names the panel for the one thing it offers', () => {
      expect(findTitle().text()).toBe('Install');
    });

    it('renders one snippet, without the registry configuration the setup drawer carries', () => {
      expect(wrapper.findAllComponents(SnippetCodeBlock)).toHaveLength(1);
    });

    it('gives the copy button a label, because the button itself carries only an icon', () => {
      expect(findSnippet().props('copyText')).toBe('Copy the dependency declaration');
    });

    it('says nothing about instructions being unavailable, because they are not', () => {
      expect(findUnavailable().exists()).toBe(false);
    });
  });

  describe('the snippet it builds', () => {
    it('declares the Maven dependency this version publishes', () => {
      createComponent();

      expect(findSnippet().props('snippet')).toBe(MAVEN_DEPENDENCY);
    });

    it('pins the npm install command to this version, under the scoped package name', () => {
      createComponent({ format: 'NPM' });

      expect(findSnippet().props('snippet')).toBe('npm install @acme/ui-components@3.2.1');
    });

    it('pins the Go install command to this module path and version', () => {
      createComponent({ format: 'GO' });

      expect(findSnippet().props('snippet')).toBe('go get gitlab.example.com/group/module@v1.2.0');
    });

    it('pins the RPM install to the build this page shows', () => {
      createComponent({ format: 'RPM' });

      expect(findSnippet().props('snippet')).toBe(
        "sudo dnf install 'acme-tools-2:1.4.2-3.el9.x86_64'",
      );
    });

    it("keeps the RPM install for a version carrying rpm's '^'", () => {
      createComponent({
        format: 'RPM',
        version: { ...REPOSITORY_FOR.RPM.version, version: '1.4.2^git1a2b3c' },
      });

      expect(findSnippet().props('snippet')).toBe(
        "sudo dnf install 'acme-tools-2:1.4.2^git1a2b3c-3.el9.x86_64'",
      );
    });

    describe('for an RPM source build', () => {
      beforeEach(() => {
        createComponent({
          format: 'RPM',
          version: { ...REPOSITORY_FOR.RPM.version, architecture: 'src' },
        });
      });

      it('titles the panel as a download', () => {
        expect(findTitle().text()).toBe('Download the source package');
      });

      it('offers dnf5 and dnf4, and downloads with dnf5 first', () => {
        expect(
          findSelector()
            .props('items')
            .map(({ text }) => text),
        ).toEqual(['dnf5', 'dnf4']);
        expect(findSnippet().props('snippet')).toBe(
          "sudo dnf download --srpm 'acme-tools-2:1.4.2-3.el9.src'",
        );
        expect(findUnavailable().exists()).toBe(false);
      });

      describe('when dnf4 is chosen', () => {
        beforeEach(() => selectTool('dnf4'));

        it('installs the download plugin, then downloads with its flag', () => {
          expect(findSnippet().props('snippet')).toBe(
            "sudo dnf install dnf-plugins-core && sudo dnf download --source 'acme-tools-2:1.4.2-3.el9.src'",
          );
        });
      });
    });

    it.each(['DEBIAN', 'GO', 'MAVEN', 'NPM', 'RPM'])(
      'names no credential in the %s snippet',
      (format) => {
        createComponent({ format });

        expect(findSnippet().props('snippet')).not.toContain('ARTIFACT_REGISTRY_TOKEN');
      },
    );
  });

  describe('the build tool it composes for', () => {
    it.each`
      format     | tools
      ${'MAVEN'} | ${['maven', 'gradle_groovy', 'gradle_kotlin', 'sbt']}
      ${'NPM'}   | ${['npm', 'yarn', 'pnpm']}
    `('offers a $format repository the tools the setup drawer offers', ({ format, tools }) => {
      createComponent({ format });

      expect(
        findSelector()
          .props('items')
          .map(({ value }) => value),
      ).toEqual(tools);
    });

    it('offers the first tool until one is chosen', () => {
      createComponent();

      expect(findSelector().props('selected')).toBe('maven');
    });

    describe('when the format changes under a chosen one', () => {
      beforeEach(() => {
        createComponent();
      });

      it('falls back to the first tool', async () => {
        await selectTool('gradle_kotlin');

        await wrapper.setProps({ format: 'NPM', artifact: REPOSITORY_FOR.NPM.package });

        expect(findSelector().props('selected')).toBe('npm');
        expect(findSnippet().props('snippet')).toBe('npm install @acme/ui-components@3.2.1');
      });
    });

    it.each`
      format     | tool               | code
      ${'MAVEN'} | ${'gradle_kotlin'} | ${'implementation("com.example.tools:payment-core:3.2.1")'}
      ${'MAVEN'} | ${'sbt'}           | ${'libraryDependencies += "com.example.tools" % "payment-core" % "3.2.1"'}
      ${'NPM'}   | ${'pnpm'}          | ${'pnpm add @acme/ui-components@3.2.1'}
    `('recomposes the snippet for $tool', async ({ format, tool, code }) => {
      createComponent({ format });

      await selectTool(tool);

      expect(findSnippet().props('snippet')).toBe(code);
    });

    it('pins the Debian install to the build this page shows', () => {
      createComponent({ format: 'DEBIAN' });

      expect(findSnippet().props('snippet')).toBe("sudo apt install 'acme-tools:amd64=1.4.2-1'");
    });

    it('offers no tool selector for an RPM binary build, which has a single install command', () => {
      createComponent({ format: 'RPM' });

      expect(findSelector().exists()).toBe(false);
      expect(findSnippet().exists()).toBe(true);
    });
  });

  describe('the documentation it points at', () => {
    it.each`
      format      | text                                                                     | path
      ${'GO'}     | ${'For more information on the Go registry, see the documentation.'}     | ${'https://docs.gitlab.com/artifact-central/formats/go/'}
      ${'MAVEN'}  | ${'For more information on the Maven registry, see the documentation.'}  | ${'https://docs.gitlab.com/artifact-central/formats/maven/'}
      ${'NPM'}    | ${'For more information on the npm registry, see the documentation.'}    | ${'https://docs.gitlab.com/artifact-central/formats/npm/'}
      ${'RPM'}    | ${'For more information on the RPM registry, see the documentation.'}    | ${'https://docs.gitlab.com/artifact-central/formats/rpm/'}
      ${'DEBIAN'} | ${'For more information on the Debian registry, see the documentation.'} | ${'https://docs.gitlab.com/artifact-central/formats/debian/'}
    `('names the $format registry and links its page', ({ format, text, path }) => {
      createComponent({ format });

      expect(findFooter().text()).toBe(text);
      expect(findDocLink().attributes('href')).toBe(path);
    });
  });

  describe('when the snippet cannot be composed', () => {
    const UNCOMPOSABLE = [
      ['the Maven artifact beside the version is null', { artifact: null }],
      ['the npm artifact beside the version is null', { format: 'NPM', artifact: null }],
      ['no client base URL reached the browser', { provide: { clientBaseUrl: '' } }],
      [
        'the version string is not a safe coordinate',
        { version: { ...REPOSITORY_FOR.MAVEN.version, version: '1.0<x' } },
      ],
    ];

    describe.each(UNCOMPOSABLE)('because %s', (_outcome, overrides) => {
      beforeEach(() => {
        createComponent(overrides);
      });

      it('renders no snippet', () => {
        expect(findSnippet().exists()).toBe(false);
        expect(findSelector().exists()).toBe(false);
      });

      it('says why the instructions are missing', () => {
        expect(findUnavailable().text()).toBe(
          'Install instructions are unavailable because the package could not be loaded.',
        );
      });
    });

    describe('when a source build has no snippet', () => {
      beforeEach(() => {
        createComponent({
          format: 'RPM',
          artifact: null,
          version: { ...REPOSITORY_FOR.RPM.version, architecture: 'src' },
        });
      });

      it('words the missing instructions as a download, matching the panel title', () => {
        expect(findTitle().text()).toBe('Download the source package');
        expect(findUnavailable().text()).toBe(
          'Download instructions are unavailable because the package could not be loaded.',
        );
      });
    });

    it('keeps the panel and its documentation link, which do not depend on the artifact', () => {
      createComponent({ artifact: null });

      expect(findPanel().exists()).toBe(true);
      expect(findDocLink().attributes('href')).toBe(
        'https://docs.gitlab.com/artifact-central/formats/maven/',
      );
    });

    it('names no module placeholder in place of the coordinates it lacks', () => {
      createComponent({ artifact: null });

      expect(wrapper.text()).not.toContain('com.example');
    });
  });

  describe('Go module checksums', () => {
    it('renders zip and go.mod h1 checksums with copy buttons for a Go version', () => {
      createComponent({ format: 'GO' });

      expect(findChecksumsPanel().exists()).toBe(true);
      expect(findChecksumRow('zip-h1').text()).toContain('Module zip (h1):');
      expect(findChecksumRow('zip-h1').text()).toContain(REPOSITORY_FOR.GO.version.zipH1);
      expect(findChecksumRow('zip-h1').findComponent(ClipboardButton).props('text')).toBe(
        REPOSITORY_FOR.GO.version.zipH1,
      );
      expect(findChecksumRow('mod-h1').text()).toContain('go.mod (h1):');
      expect(findChecksumRow('mod-h1').text()).toContain(REPOSITORY_FOR.GO.version.modH1);
      expect(findChecksumRow('mod-h1').findComponent(ClipboardButton).props('text')).toBe(
        REPOSITORY_FOR.GO.version.modH1,
      );
    });

    it('leaves out a checksum the version does not carry', () => {
      createComponent({ format: 'GO', version: { ...REPOSITORY_FOR.GO.version, zipH1: null } });

      expect(findChecksumRow('zip-h1').exists()).toBe(false);
      expect(findChecksumRow('mod-h1').exists()).toBe(true);
    });

    it('renders no checksums panel for a Go version without checksums', () => {
      createComponent({
        format: 'GO',
        version: { ...REPOSITORY_FOR.GO.version, zipH1: null, modH1: null },
      });

      expect(findChecksumsPanel().exists()).toBe(false);
    });

    it.each(['MAVEN', 'NPM'])('renders no Go checksums panel for %s', (format) => {
      createComponent({ format });

      expect(findChecksumsPanel().exists()).toBe(false);
    });
  });

  describe('RPM version details', () => {
    const rpmVersion = (overrides) => ({ ...REPOSITORY_FOR.RPM.version, ...overrides });
    const SHA256 = 'e3b0c442'.repeat(8);

    it.each`
      key               | label              | value
      ${'epoch'}        | ${'Epoch:'}        | ${'2'}
      ${'release'}      | ${'Release:'}      | ${'3.el9'}
      ${'architecture'} | ${'Architecture:'} | ${'x86_64'}
      ${'fileName'}     | ${'File name:'}    | ${'acme-tools-1.4.2-3.el9.x86_64.rpm'}
      ${'summary'}      | ${'Summary:'}      | ${'Command-line tools for Acme services'}
      ${'sha256'}       | ${'SHA-256:'}      | ${SHA256}
    `('renders the $key row', ({ key, label, value }) => {
      createComponent({ format: 'RPM' });

      expect(findDetailLabel(key).text()).toBe(label);
      expect(findDetailValue(key).text()).toBe(value);
    });

    it('offers to copy only the SHA-256 checksum', () => {
      createComponent({ format: 'RPM' });

      const buttons = findDetailsPanel().findAllComponents(ClipboardButton);

      expect(buttons).toHaveLength(1);
      expect(buttons.at(0).props()).toMatchObject({
        text: SHA256,
        title: 'Copy SHA-256 checksum',
      });
    });

    describe('when the package declares no epoch', () => {
      beforeEach(() => {
        createComponent({ format: 'RPM', version: rpmVersion({ epoch: null }) });
      });

      it('omits the epoch row and keeps the others', () => {
        expect(findDetail('epoch').exists()).toBe(false);
        expect(findDetail('release').exists()).toBe(true);
      });
    });

    it('renders a declared epoch of 0', () => {
      createComponent({ format: 'RPM', version: rpmVersion({ epoch: 0 }) });

      expect(findDetailValue('epoch').text()).toBe('0');
    });

    describe('when every RPM field is null', () => {
      beforeEach(() => {
        createComponent({
          format: 'RPM',
          version: rpmVersion({
            epoch: null,
            release: null,
            architecture: null,
            fileName: null,
            summary: null,
            sha256: null,
          }),
        });
      });

      it('omits the panel', () => {
        expect(findDetailsPanel().exists()).toBe(false);
      });
    });

    it.each(['MAVEN', 'NPM'])('renders no Details panel for %s', (format) => {
      createComponent({ format });

      expect(findDetailsPanel().exists()).toBe(false);
    });
  });

  describe('Debian version details', () => {
    const SHA256 = 'a1b2c3d4'.repeat(8);

    describe('when the version carries every detail', () => {
      beforeEach(() => {
        createComponent({ format: 'DEBIAN' });
      });

      it.each`
        key               | label              | value
        ${'suite'}        | ${'Suite:'}        | ${'bookworm'}
        ${'component'}    | ${'Component:'}    | ${'main'}
        ${'architecture'} | ${'Architecture:'} | ${'amd64'}
        ${'fileName'}     | ${'File name:'}    | ${'acme-tools_1.4.2-1_amd64.deb'}
        ${'sha256'}       | ${'SHA-256:'}      | ${SHA256}
      `('renders the $key row', ({ key, label, value }) => {
        expect(findDetailLabel(key).text()).toBe(label);
        expect(findDetailValue(key).text()).toBe(value);
      });

      it('offers to copy only the SHA-256 checksum', () => {
        const buttons = findDetailsPanel().findAllComponents(ClipboardButton);

        expect(buttons).toHaveLength(1);
        expect(buttons.at(0).props('text')).toBe(SHA256);
      });
    });

    describe('when the version carries no component', () => {
      beforeEach(() => {
        createComponent({
          format: 'DEBIAN',
          version: { ...REPOSITORY_FOR.DEBIAN.version, component: null },
        });
      });

      it('omits the component row and keeps the others', () => {
        expect(findDetail('component').exists()).toBe(false);
        expect(findDetail('suite').exists()).toBe(true);
      });
    });
  });
});
