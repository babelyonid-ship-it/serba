import { shallowMount } from '@vue/test-utils';
import App from '~/projects/new/components/app.vue';
import NewNamespacePage from '~/vue_shared/new_namespace/new_namespace_page.vue';

describe('Experimental new project creation app', () => {
  let wrapper;

  const createComponent = (propsData) => {
    wrapper = shallowMount(App, {
      propsData: { rootPath: '/', projectsUrl: '/dashboard/projects', ...propsData },
    });
  };

  const findNewNamespacePage = () => wrapper.findComponent(NewNamespacePage);

  it('passes custom new project guideline text to underlying component', () => {
    const DEMO_GUIDELINES = 'Demo guidelines';
    const guidelineSelector = '#new-project-guideline';
    createComponent({
      newProjectGuidelines: DEMO_GUIDELINES,
    });

    expect(wrapper.find(guidelineSelector).text()).toBe(DEMO_GUIDELINES);
  });

  it('creates correct panels', () => {
    createComponent();

    expect(findNewNamespacePage().props('panels')).toMatchSnapshot();
  });

  describe.each`
    isCiCdAvailable | outcome
    ${false}        | ${'does not show CI/CD panel'}
    ${true}         | ${'shows CI/CD panel'}
  `('when isCiCdAvailable is $isCiCdAvailable', ({ isCiCdAvailable, outcome }) => {
    beforeEach(() => {
      createComponent({
        isCiCdAvailable,
      });
    });

    it(`${outcome}`, () => {
      expect(
        Boolean(
          findNewNamespacePage()
            .props()
            .panels.find((p) => p.name === 'cicd_for_external_repo'),
        ),
      ).toBe(isCiCdAvailable);
    });
  });

  describe.each`
    canImportProjects | outcome
    ${false}          | ${'does not show Import panel'}
    ${true}           | ${'shows Import panel'}
  `('when canImportProjects is $canImportProjects', ({ canImportProjects, outcome }) => {
    beforeEach(() => {
      createComponent({
        canImportProjects,
      });
    });

    it(`${outcome}`, () => {
      expect(
        findNewNamespacePage()
          .props()
          .panels.some((p) => p.name === 'import_project'),
      ).toBe(canImportProjects);
    });
  });

  describe.each`
    showBuiltInProjectTemplates | outcome
    ${false}                    | ${'forwards showBuiltInProjectTemplates as false'}
    ${true}                     | ${'forwards showBuiltInProjectTemplates as true'}
  `(
    'when showBuiltInProjectTemplates is $showBuiltInProjectTemplates',
    ({ showBuiltInProjectTemplates, outcome }) => {
      beforeEach(() => {
        createComponent({
          showBuiltInProjectTemplates,
        });
      });

      it(`${outcome}`, () => {
        expect(findNewNamespacePage().props('showBuiltInProjectTemplates')).toBe(
          showBuiltInProjectTemplates,
        );
      });
    },
  );

  it('creates correct breadcrumbs for top-level projects', () => {
    createComponent();

    expect(findNewNamespacePage().props('initialBreadcrumbs')).toEqual([
      { href: '/', text: 'Your work' },
      { href: '/dashboard/projects', text: 'Projects' },
      { href: '#index', text: 'New project' },
    ]);
  });

  it('creates correct breadcrumbs for projects within groups', () => {
    createComponent({ parentGroupUrl: '/parent-group', parentGroupName: 'Parent Group' });

    expect(findNewNamespacePage().props('initialBreadcrumbs')).toEqual([
      { href: '/parent-group', text: 'Parent Group' },
      { href: '#index', text: 'New project' },
    ]);
  });
});
