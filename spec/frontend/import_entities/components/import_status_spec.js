import { GlAccordionItem, GlBadge, GlIcon, GlLink } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import ImportStatus from '~/import_entities/components/import_status.vue';
import { STATUSES } from '~/import_entities/constants';

describe('Import entities status component', () => {
  let wrapper;

  const mockStatItems = { label: 100, note: 200 };

  const createComponent = (propsData, { provide } = {}) => {
    wrapper = shallowMount(ImportStatus, {
      propsData,
      provide,
    });
  };

  const findGlLink = () => wrapper.findComponent(GlLink);

  describe('success status', () => {
    const getStatusText = () => wrapper.findComponent(GlBadge).text();
    const getStatusIcon = () => wrapper.findComponent(GlBadge).props('icon');

    describe('when no stats are provided', () => {
      it('displays finished status as complete', () => {
        createComponent({
          status: STATUSES.FINISHED,
        });
        expect(getStatusText()).toBe('Complete');
      });
    });

    describe('when all stats items were processed', () => {
      it('displays finished status as complete', () => {
        createComponent({
          status: STATUSES.FINISHED,
          stats: {
            fetched: { ...mockStatItems },
            imported: { ...mockStatItems },
          },
        });

        expect(getStatusText()).toBe('Complete');
        expect(getStatusIcon()).toBe('status-success');
      });
    });

    describe('when some stats items were not processed', () => {
      it('displays finished status as partial', () => {
        createComponent({
          status: STATUSES.FINISHED,
          stats: {
            fetched: { ...mockStatItems },
            imported: { ...mockStatItems, label: 50 },
          },
        });

        expect(getStatusText()).toBe('Partially completed');
        expect(getStatusIcon()).toBe('status-alert');
      });
    });
  });

  describe('details drawer', () => {
    const findDetailsDrawer = () => wrapper.findComponent(GlAccordionItem);

    describe('when stats are provided', () => {
      it('renders details drawer to be present', () => {
        createComponent({
          status: 'created',
          stats: { fetched: { label: 1 }, imported: { label: 0 } },
        });

        expect(findDetailsDrawer().exists()).toBe(true);
      });
    });

    describe('when no stats are provided', () => {
      it('does not render details drawer', () => {
        createComponent({
          status: 'created',
        });

        expect(findDetailsDrawer().exists()).toBe(false);
      });
    });

    describe('when stats are empty', () => {
      it('does not render details drawer', () => {
        createComponent({
          status: 'created',
          stats: { fetched: {}, imported: {} },
        });

        expect(findDetailsDrawer().exists()).toBe(false);
      });
    });

    describe('when no known stats are provided', () => {
      it('does not render details drawer', () => {
        createComponent({
          status: 'created',
          stats: {
            fetched: {
              UNKNOWN_STAT: 100,
            },
            imported: {
              UNKNOWN_STAT: 0,
            },
          },
        });

        expect(findDetailsDrawer().exists()).toBe(false);
      });
    });
  });

  describe('stats display', () => {
    const getStatusIcon = () =>
      wrapper.findComponent(GlAccordionItem).findComponent(GlIcon).props().name;

    const createComponentWithStats = ({ fetched, imported, status = 'created' }) => {
      createComponent({
        status,
        stats: {
          fetched: { label: fetched },
          imported: { label: imported },
        },
      });
    };

    describe('when imported is 0', () => {
      it('displays scheduled status', () => {
        createComponentWithStats({
          fetched: 100,
          imported: 0,
        });

        expect(getStatusIcon()).toBe('status-scheduled');
      });
    });

    describe('when imported is not equal to fetched and import is not finished', () => {
      it('displays running status', () => {
        createComponentWithStats({
          fetched: 100,
          imported: 10,
        });

        expect(getStatusIcon()).toBe('status-running');
      });
    });

    describe('when imported is not equal to fetched and import is finished', () => {
      it('displays alert status', () => {
        createComponentWithStats({
          fetched: 100,
          imported: 10,
          status: STATUSES.FINISHED,
        });

        expect(getStatusIcon()).toBe('status-alert');
      });
    });

    describe('when imported is equal to fetched', () => {
      it('displays success status', () => {
        createComponentWithStats({
          fetched: 100,
          imported: 100,
        });

        expect(getStatusIcon()).toBe('status-success');
      });
    });
  });

  describe('show details link', () => {
    const mockDetailsPath = 'details_path';
    const mockProjectId = 29;
    const mockCompleteStats = {
      fetched: { ...mockStatItems },
      imported: { ...mockStatItems },
    };
    const mockIncompleteStats = {
      fetched: { ...mockStatItems },
      imported: { ...mockStatItems, label: 50 },
    };

    describe.each`
      detailsPath        | partialImport | expectLink
      ${undefined}       | ${false}      | ${false}
      ${undefined}       | ${true}       | ${false}
      ${mockDetailsPath} | ${false}      | ${false}
      ${mockDetailsPath} | ${true}       | ${true}
    `(
      'when detailsPath is $detailsPath, partial import is $partialImport',
      ({ detailsPath, partialImport, expectLink }) => {
        beforeEach(() => {
          createComponent(
            {
              projectId: mockProjectId,
              status: STATUSES.FINISHED,
              stats: partialImport ? mockIncompleteStats : mockCompleteStats,
            },
            {
              provide: {
                detailsPath,
              },
            },
          );
        });

        it(`${expectLink ? 'renders' : 'does not render'} import details link`, () => {
          expect(findGlLink().exists()).toBe(expectLink);
          if (expectLink) {
            expect(findGlLink().attributes('href')).toBe(
              `${mockDetailsPath}?project_id=${mockProjectId}`,
            );
          }
        });
      },
    );
  });
});
