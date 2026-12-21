import timezoneMock from 'timezone-mock';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';

// timezone-mock moves Date to US Pacific time, but Intl keeps formatting in GMT,
// so Intl also gets America/Los_Angeles as its default time zone.
export const useTimeZoneWestOfUtc = () => {
  beforeEach(() => {
    const { DateTimeFormat } = Intl;

    jest
      .spyOn(Intl, 'DateTimeFormat')
      .mockImplementation(
        (locales, options) =>
          new DateTimeFormat(locales, { timeZone: 'America/Los_Angeles', ...options }),
      );
    timezoneMock.register('US/Pacific');
    localeDateFormat.reset();
  });

  afterEach(() => {
    timezoneMock.unregister();
    localeDateFormat.reset();
  });
};
