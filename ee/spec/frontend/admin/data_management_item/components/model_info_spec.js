import { GlCard, GlLink, GlSprintf } from '@gitlab/ui';
import models from 'test_fixtures/api/admin/data_management/snippet_repositories.json';
import ModelInfo from 'ee/admin/data_management_item/components/model_info.vue';
import TimeAgo from '~/vue_shared/components/time_ago_tooltip.vue';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import { convertObjectPropsToCamelCase } from '~/lib/utils/common_utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('ModelInfo', () => {
  let wrapper;

  const [rawModel] = models;
  const model = convertObjectPropsToCamelCase(rawModel, { deep: true });

  const defaultProps = { model };

  const createComponent = ({ props } = { props: {} }) => {
    wrapper = shallowMountExtended(ModelInfo, {
      propsData: { ...defaultProps, ...props },
      stubs: { GlCard, GlSprintf },
    });
  };

  const findHeading = () => wrapper.find('h5');
  const findModelId = () => wrapper.findByTestId('model-id');
  const findSize = () => wrapper.findByTestId('size');
  const findCreatedAt = () => wrapper.findByTestId('created-at');
  const findModelLinks = () => wrapper.findByTestId('model-links');
  const findLinks = () => findModelLinks().findAllComponents(GlLink);

  it('renders card header', () => {
    createComponent();

    expect(findHeading().text()).toContain('Model information');
  });

  it('renders model id', () => {
    createComponent();

    expect(findModelId().text()).toBe(`Model ID: ${model.recordIdentifier}`);
    expect(findModelId().findComponent(ClipboardButton).props()).toEqual(
      expect.objectContaining({
        title: 'Copy',
        text: String(model.recordIdentifier),
      }),
    );
  });

  describe('when fileSize is defined', () => {
    it('renders fileSize', () => {
      createComponent({ props: { model: { ...model, fileSize: 1024 } } });

      expect(findSize().text()).toBe('Storage: 1.00 KiB');
    });
  });

  describe('when fileSize is unknown', () => {
    it('renders unknown', () => {
      createComponent({ props: { model: { ...model, fileSize: null } } });

      expect(findSize().text()).toBe('Storage: Unknown');
    });
  });

  describe('when createdAt is defined', () => {
    it('renders createdAt', () => {
      createComponent({ props: { model: { ...model, createdAt: '2024-01-01T00:00:00Z' } } });

      expect(findCreatedAt().text()).toContain('Created:');
      expect(findCreatedAt().findComponent(TimeAgo).props('time')).toBe('2024-01-01T00:00:00Z');
    });
  });

  describe('when createdAt is unknown', () => {
    it('renders unknown', () => {
      createComponent({ props: { model: { ...model, createdAt: null } } });

      expect(findCreatedAt().text()).toBe('Created: Unknown');
    });
  });

  describe('links', () => {
    const viewModelLink = {
      type: 'view_model',
      text: 'View snippet',
      link: 'http://test.host/snippets/1',
    };
    const modelDocsLink = {
      type: 'model_docs',
      text: 'Snippet documentation',
      link: 'http://test.host/help/user/snippets',
    };
    const troubleshootingLink = {
      type: 'troubleshooting',
      text: 'Troubleshooting docs',
      link: 'http://test.host/help/administration/geo/replication/troubleshooting',
    };

    describe('when all links are present', () => {
      beforeEach(() => {
        createComponent({
          props: {
            model: { ...model, links: [viewModelLink, modelDocsLink, troubleshootingLink] },
          },
        });
      });

      it('renders the links in API order with href and text', () => {
        const links = findLinks().wrappers;

        expect(links.map((link) => link.text())).toEqual([
          'View snippet',
          'Snippet documentation',
          'Troubleshooting docs',
        ]);
        expect(links.map((link) => link.attributes('href'))).toEqual([
          viewModelLink.link,
          modelDocsLink.link,
          troubleshootingLink.link,
        ]);
      });

      it('opens only the documentation links in a new tab', () => {
        expect(findLinks().wrappers.map((link) => link.attributes('target'))).toEqual([
          undefined,
          '_blank',
          '_blank',
        ]);
      });
    });

    describe('when a link type is missing', () => {
      beforeEach(() => {
        createComponent({
          props: { model: { ...model, links: [modelDocsLink, troubleshootingLink] } },
        });
      });

      it('renders only the links it has', () => {
        expect(findLinks().wrappers.map((link) => link.text())).toEqual([
          'Snippet documentation',
          'Troubleshooting docs',
        ]);
      });
    });

    describe.each`
      description | links
      ${'empty'}  | ${[]}
      ${'absent'} | ${undefined}
    `('when links is $description', ({ links }) => {
      beforeEach(() => {
        createComponent({ props: { model: { ...model, links } } });
      });

      it('does not render links', () => {
        expect(findModelLinks().exists()).toBe(false);
      });
    });
  });
});
