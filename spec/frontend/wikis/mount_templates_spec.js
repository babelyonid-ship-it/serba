import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { mountWikiTemplates } from '~/wikis/mount_templates';
import WikiTemplatesApp from '~/wikis/components/wiki_templates_app.vue';
import projectWikiPagesQuery from '~/wikis/graphql/wiki_pages.query.graphql';

jest.mock('~/lib/utils/vue3compat/init_vue_app', () => ({ initVueApp: jest.fn(() => 'app') }));

describe('mountWikiTemplates', () => {
  const createMountPoint = () => {
    const el = document.createElement('div');
    el.id = 'js-vue-wiki-templates';
    Object.assign(el.dataset, {
      containerFullPath: 'group/project',
      wikiBasePath: '/group/project/-/wikis',
      templatesUrl: '/group/project/-/wikis/templates',
      newTemplateUrl: '/group/project/-/wikis/templates/new-template?view=create',
      newFromTemplateUrl: '/group/project/-/wikis/new?back_url=%2Ftemplates',
      cloneSshUrl: 'ssh://clone',
      cloneHttpUrl: 'http://clone',
      sortDirection: 'desc',
      canCreate: 'true',
    });
    document.body.appendChild(el);

    return el;
  };

  afterEach(() => {
    document.body.innerHTML = '';
  });

  describe('without a mount point', () => {
    it('does not mount the app', () => {
      expect(mountWikiTemplates()).toBe(false);
      expect(initVueApp).not.toHaveBeenCalled();
    });
  });

  describe('with a mount point', () => {
    let el;

    beforeEach(() => {
      el = createMountPoint();
    });

    it('mounts the app with the project query by default', () => {
      expect(mountWikiTemplates()).toBe('app');
      expect(initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          el,
          name: 'WikiTemplatesRoot',
          component: WikiTemplatesApp,
          provide: {
            wikiPagesQuery: projectWikiPagesQuery,
            containerFullPath: 'group/project',
            wikiBasePath: '/group/project/-/wikis',
            templatesUrl: '/group/project/-/wikis/templates',
            newTemplateUrl: '/group/project/-/wikis/templates/new-template?view=create',
            newFromTemplateUrl: '/group/project/-/wikis/new?back_url=%2Ftemplates',
            cloneSshUrl: 'ssh://clone',
            cloneHttpUrl: 'http://clone',
            sortDirection: 'desc',
            canCreate: true,
          },
        }),
      );
    });

    it('mounts the app with the given query', () => {
      const wikiPagesQuery = { kind: 'Document', definitions: [] };

      mountWikiTemplates({ wikiPagesQuery });

      expect(initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ wikiPagesQuery }),
        }),
      );
    });
  });
});
