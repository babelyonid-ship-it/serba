import { PRESET_TYPES } from 'ee/roadmap/constants';
import * as roadmapItemUtils from 'ee/roadmap/utils/roadmap_item_utils';

import { dateFromString } from 'helpers/datetime_helpers';
import { newDate } from '~/lib/utils/datetime_utility';
import { rawEpics, mockQuarterly, mockMonthly, mockWeekly } from '../mock_data';

describe('processRoadmapItemDates', () => {
  const timeframeStartDate = new Date(2017, 0, 1);
  const timeframeEndDate = new Date(2017, 11, 31);

  describe('when epic dates are outside timeframe range', () => {
    let updatedEpic;

    beforeEach(() => {
      const mockEpic = {
        originalStartDate: new Date(2016, 11, 15),
        originalEndDate: new Date(2018, 0, 1),
      };
      updatedEpic = roadmapItemUtils.processRoadmapItemDates(
        mockEpic,
        timeframeStartDate,
        timeframeEndDate,
      );
    });

    it('should set `startDateOutOfRange`/`endDateOutOfRange` as true and `startDate` and `endDate` to dates of timeframe range', () => {
      expect(updatedEpic.startDateOutOfRange).toBe(true);
      expect(updatedEpic.endDateOutOfRange).toBe(true);
      expect(updatedEpic.startDate.getTime()).toBe(timeframeStartDate.getTime());
      expect(updatedEpic.endDate.getTime()).toBe(timeframeEndDate.getTime());
    });
  });

  describe('when epic dates are within timeframe range', () => {
    let mockEpic;
    let updatedEpic;

    beforeEach(() => {
      mockEpic = {
        originalStartDate: new Date(2017, 2, 10),
        originalEndDate: new Date(2017, 6, 22),
      };
      updatedEpic = roadmapItemUtils.processRoadmapItemDates(
        mockEpic,
        timeframeStartDate,
        timeframeEndDate,
      );
    });

    it('should set `startDateOutOfRange`/`endDateOutOfRange` as false and `startDate` and `endDate` to actual epic dates', () => {
      expect(updatedEpic.startDateOutOfRange).toBe(false);
      expect(updatedEpic.endDateOutOfRange).toBe(false);
      expect(updatedEpic.startDate.getTime()).toBe(mockEpic.originalStartDate.getTime());
      expect(updatedEpic.endDate.getTime()).toBe(mockEpic.originalEndDate.getTime());
    });
  });

  describe('when epic dates are undefined', () => {
    let updatedEpic;

    beforeEach(() => {
      const mockEpic = {
        startDateUndefined: true,
        endDateUndefined: true,
      };
      updatedEpic = roadmapItemUtils.processRoadmapItemDates(
        mockEpic,
        timeframeStartDate,
        timeframeEndDate,
      );
    });

    it('should set `startDate` and `endDate` to timeframe start and end dates', () => {
      expect(updatedEpic.startDate.getTime()).toBe(timeframeStartDate.getTime());
      expect(updatedEpic.endDate.getTime()).toBe(timeframeEndDate.getTime());
    });
  });
});

describe('formatRoadmapItemDetails', () => {
  const timeframeStartDate = new Date(2017, 0, 1);
  const timeframeEndDate = new Date(2017, 11, 31);
  const rawEpic = rawEpics[0];

  it('Should return formatted Epic object from raw Epic object', () => {
    const epic = roadmapItemUtils.formatRoadmapItemDetails(
      rawEpic,
      timeframeStartDate,
      timeframeEndDate,
    );

    expect(epic.id).toBe(rawEpic.id);
    expect(epic.name).toBe(rawEpic.name);
    expect(epic.groupId).toBe(rawEpic.group_id);
    expect(epic.groupName).toBe(rawEpic.group_name);
  });

  describe('when dates are present', () => {
    const mockRawEpic = {
      start_date: '2017-2-15',
      end_date: '2017-7-22',
    };
    let epic;

    beforeEach(() => {
      epic = roadmapItemUtils.formatRoadmapItemDetails(
        mockRawEpic,
        timeframeStartDate,
        timeframeEndDate,
      );
    });

    it('should return formatted Epic object with `startDate`/`endDate` and `originalStartDate`/originalEndDate` initialized', () => {
      const startDate = newDate(mockRawEpic.start_date);
      const endDate = newDate(mockRawEpic.end_date);

      expect(epic.startDate.getTime()).toBe(startDate.getTime());
      expect(epic.originalStartDate.getTime()).toBe(startDate.getTime());
      expect(epic.endDate.getTime()).toBe(endDate.getTime());
      expect(epic.originalEndDate.getTime()).toBe(endDate.getTime());
    });
  });

  describe('when dates are null/undefined', () => {
    let epic;

    beforeEach(() => {
      epic = roadmapItemUtils.formatRoadmapItemDetails({}, timeframeStartDate, timeframeEndDate);
    });

    it('should return formatted Epic object with `startDateUndefined`/startDateUndefined` set to true', () => {
      expect(epic.originalStartDate).toBeUndefined();
      expect(epic.originalEndDate).toBeUndefined();
      expect(epic.startDateUndefined).toBe(true);
      expect(epic.endDateUndefined).toBe(true);
    });
  });
});

describe('lastTimeframeIndex', () => {
  it('should return last index of the timeframe array', () => {
    const timeframe = [1, 2, 3, 4];

    expect(roadmapItemUtils.lastTimeframeIndex(timeframe)).toBe(3);
  });
});

describe('timeframeStartDate', () => {
  describe.each`
    presetType               | startDate                              | timeframe
    ${PRESET_TYPES.QUARTERS} | ${mockQuarterly.timeframe[0].range[0]} | ${mockQuarterly.timeframe}
    ${PRESET_TYPES.MONTHS}   | ${mockMonthly.timeframe[0]}            | ${mockMonthly.timeframe}
    ${PRESET_TYPES.WEEKS}    | ${mockWeekly.timeframe[0]}             | ${mockWeekly.timeframe}
  `('when preset type is $presetType', ({ presetType, startDate, timeframe }) => {
    let result;

    beforeEach(() => {
      result = roadmapItemUtils.timeframeStartDate(presetType, timeframe);
    });

    it('should return starting date for the timeframe range array', () => {
      expect(result).toEqual(startDate);
    });
  });
});

describe('timeframeEndDate', () => {
  /*
    Note: there are inconsistencies in how timeframes are generated.

    A monthly timeframe generated with roadmap_util's getTimeframeForRangeType function -
      will always set its last item to the ending date for that month.
      E.g., [ Oct 1, Nov 1, Dec 31 ]

      The same is true of quarterly timeframes generated with getTimeframeForRangeType
      E.g., [ ..., { range: [ Oct 1, Nov 1, Dec 31 ] }]

    In comparison, a weekly timeframe won't have its last item set to the ending date for the week.
      E.g., [ Oct 25, Nov 1, Nov 8 ]

      In this example,
      roadmapItemUtils.timeframeEndDate([ Oct 25, Nov 1, Nov 8 ]) should return 'Nov 15'
   */
  describe.each`
    presetType               | endDate                          | timeframe
    ${PRESET_TYPES.QUARTERS} | ${dateFromString('Jun 30 2022')} | ${mockQuarterly.timeframe}
    ${PRESET_TYPES.MONTHS}   | ${dateFromString('Dec 31 2020')} | ${mockMonthly.timeframe}
    ${PRESET_TYPES.WEEKS}    | ${dateFromString('Jan 03 2021')} | ${mockWeekly.timeframe}
  `('when preset type is $presetType', ({ presetType, endDate, timeframe }) => {
    let result;

    beforeEach(() => {
      result = roadmapItemUtils.timeframeEndDate(presetType, timeframe);
    });

    it('should return ending date for the timeframe range array', () => {
      expect(result).toEqual(endDate);
    });
  });
});
