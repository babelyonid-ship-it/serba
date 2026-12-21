import { shallowMount } from '@vue/test-utils';
import { GlEmptyState } from '@gitlab/ui';
import EpicsListEmpty from 'ee/roadmap/components/epics_list_empty.vue';
import { DATE_RANGES, PRESET_TYPES } from 'ee/roadmap/constants';
import { getTimeframeForRangeType } from 'ee/roadmap/utils/roadmap_utils';
import { mockTimeframeInitialDate, mockSvgPath } from 'ee_jest/roadmap/mock_data';
import { TEST_HOST } from 'helpers/test_constants';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';

const TEST_EPICS_PATH = '/epics';
const TEST_NEW_EPIC_PATH = '/epics/new';

const mockTimeframeQuarters = getTimeframeForRangeType({
  timeframeRangeType: DATE_RANGES.THREE_YEARS,
  presetType: PRESET_TYPES.QUARTERS,
  initialDate: mockTimeframeInitialDate,
});
const mockTimeframeMonths = getTimeframeForRangeType({
  timeframeRangeType: DATE_RANGES.CURRENT_YEAR,
  presetType: PRESET_TYPES.MONTHS,
  initialDate: mockTimeframeInitialDate,
});
const mockTimeframeWeeks = getTimeframeForRangeType({
  timeframeRangeType: DATE_RANGES.CURRENT_QUARTER,
  presetType: PRESET_TYPES.WEEKS,
  initialDate: mockTimeframeInitialDate,
});

describe('EpicsListEmpty', () => {
  let wrapper;

  const createWrapper = ({
    isChildEpics = false,
    hasFiltersApplied = false,
    canCreateEpic = true,
    presetType = PRESET_TYPES.MONTHS,
    timeframeStart = mockTimeframeMonths[0],
    timeframeEnd = mockTimeframeMonths[mockTimeframeMonths.length - 1],
  } = {}) => {
    wrapper = extendedWrapper(
      shallowMount(EpicsListEmpty, {
        propsData: {
          presetType,
          timeframeStart,
          timeframeEnd,
          hasFiltersApplied,
        },
        provide: {
          newEpicPath: TEST_NEW_EPIC_PATH,
          listEpicsPath: TEST_EPICS_PATH,
          epicsDocsPath: TEST_HOST,
          canCreateEpic,
          emptyStateIllustrationPath: mockSvgPath,
          isChildEpics,
        },
      }),
    );
  };

  const findComponent = () => wrapper.findComponent(GlEmptyState);
  const findTitle = () => findComponent().props('title');
  const findSubTitle = () => wrapper.findByTestId('sub-title');

  it('renders default message', () => {
    createWrapper({});

    expect(findTitle()).toBe('The roadmap shows the progress of your epics along a timeline');
  });

  describe('when `hasFiltersApplied` prop is true', () => {
    beforeEach(() => {
      createWrapper({ hasFiltersApplied: true });
    });

    it('renders empty state message', () => {
      expect(findTitle()).toBe('Sorry, no epics matched your search');
    });

    it('does not render new epic button element', () => {
      expect(findComponent().props('primaryButtonLink')).toBe(null);
    });
  });

  describe('with presetType `QUARTERS`', () => {
    describe('when `hasFiltersApplied` props is false', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.QUARTERS,
          timeframeStart: mockTimeframeQuarters[0],
          timeframeEnd: mockTimeframeQuarters[mockTimeframeQuarters.length - 1],
        });
      });

      it('renders default empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To view the roadmap, add a start or due date to one of your epics in this group or its subgroups; from Jul 1, 2016 – Sep 30, 2019.',
        );
      });
    });

    describe('when `hasFiltersApplied` prop is true', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.QUARTERS,
          timeframeStart: mockTimeframeQuarters[0],
          timeframeEnd: mockTimeframeQuarters[mockTimeframeQuarters.length - 1],
          hasFiltersApplied: true,
        });
      });

      it('renders empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To widen your search, change or remove filters; from Jul 1, 2016 – Sep 30, 2019.',
        );
      });
    });
  });

  describe('with presetType `MONTHS`', () => {
    describe('when `hasFiltersApplied` props is false', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.MONTHS,
        });
      });

      it('renders default empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To view the roadmap, add a start or due date to one of your epics in this group or its subgroups; from Jan 1 – Dec 31, 2018.',
        );
      });
    });

    describe('when `hasFiltersApplied` prop is true', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.MONTHS,
          hasFiltersApplied: true,
        });
      });

      it('renders empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To widen your search, change or remove filters; from Jan 1 – Dec 31, 2018.',
        );
      });
    });
  });

  describe('with presetType `WEEKS`', () => {
    let timeframeEnd;

    beforeEach(() => {
      timeframeEnd = mockTimeframeWeeks[mockTimeframeWeeks.length - 1];
      timeframeEnd.setDate(timeframeEnd.getDate() + 6);
    });

    describe('when `hasFiltersApplied` props is false', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.WEEKS,
          timeframeStart: mockTimeframeWeeks[0],
          timeframeEnd,
        });
      });

      it('renders default empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To view the roadmap, add a start or due date to one of your epics in this group or its subgroups; from Dec 31, 2017 – Apr 6, 2018.',
        );
      });
    });

    describe('when `hasFiltersApplied` prop is true', () => {
      beforeEach(() => {
        createWrapper({
          presetType: PRESET_TYPES.WEEKS,
          timeframeStart: mockTimeframeWeeks[0],
          timeframeEnd,
          hasFiltersApplied: true,
        });
      });

      it('renders empty state sub-title', () => {
        expect(findSubTitle().text()).toBe(
          'To widen your search, change or remove filters; from Dec 31, 2017 – Apr 12, 2018.',
        );
      });
    });
  });

  describe('when `isChildEpics` is set to `true`', () => {
    beforeEach(() => {
      createWrapper({ isChildEpics: true });
    });

    it('renders empty state sub-title', () => {
      expect(findSubTitle().text()).toBe(
        'To view the roadmap, add a start or due date to one of the child epics.',
      );
    });
  });

  it('renders empty state illustration in image element with provided `emptyStateIllustrationPath`', () => {
    createWrapper({});

    expect(findComponent().props('svgPath')).toBe(mockSvgPath);
  });

  it('renders buttons for create and list epics', () => {
    createWrapper({});

    expect(findComponent().props()).toMatchObject({
      primaryButtonLink: TEST_NEW_EPIC_PATH,
      secondaryButtonLink: TEST_EPICS_PATH,
    });
  });

  describe('when `canCreateEpic` is false', () => {
    beforeEach(() => {
      createWrapper({ canCreateEpic: false });
    });

    it('does not render new epic button element', () => {
      expect(findComponent().props('primaryButtonLink')).toBe(null);
    });
  });
});
