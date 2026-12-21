import { uniqueId } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import { AGE_MAX_DAYS, AGE_MIN_DAYS, DEFAULT_AGE_DAYS } from '../constants';

export const isGlobalAgeEntry = (entry) => !entry.purl_type;

export const isBlank = (value) => String(value ?? '').trim() === '';

export const getAgeDaysError = (value) => {
  if (Number.isInteger(value) && value >= AGE_MIN_DAYS && value <= AGE_MAX_DAYS) return '';

  return sprintf(s__('SecurityOrchestration|Enter a whole number of days from %{min} to %{max}.'), {
    min: AGE_MIN_DAYS,
    max: AGE_MAX_DAYS,
  });
};

export const normalizeAgeDays = (value) => {
  const days = Math.trunc(Number(value));
  return Number.isNaN(days) ? AGE_MIN_DAYS : Math.min(Math.max(days, AGE_MIN_DAYS), AGE_MAX_DAYS);
};

export const buildAgeOverrideRows = (denied) => {
  const rows = (denied || [])
    .filter((entry) => !isGlobalAgeEntry(entry))
    .reduce((grouped, entry) => {
      if (!grouped.has(entry.newer_than)) {
        grouped.set(entry.newer_than, {
          id: uniqueId('age-override-'),
          newer_than: entry.newer_than,
          entries: [],
        });
      }
      grouped.get(entry.newer_than).entries.push(entry);
      return grouped;
    }, new Map());

  return [...rows.values()];
};

export const serializeAgeLimits = ({ denied, overrideRows }) => {
  const overrides = overrideRows.flatMap((row) => row.entries);
  const globalEntries = denied.filter(
    (entry) => isGlobalAgeEntry(entry) && !(entry.newer_than === '' && overrides.length),
  );
  const entries = [...globalEntries, ...overrides];

  return !entries.length && !overrideRows.length ? [{ newer_than: DEFAULT_AGE_DAYS }] : entries;
};

export const updateAgeRowEcosystems = (row, purlTypes) => ({
  ...row,
  entries: purlTypes.map(
    (purlType) =>
      row.entries.find((entry) => entry.purl_type === purlType) || {
        newer_than: row.newer_than,
        purl_type: purlType,
      },
  ),
});

export const updateAgeRowDays = (row, days) => ({
  ...row,
  newer_than: days,
  entries: row.entries.map((entry) => ({ ...entry, newer_than: days })),
});
