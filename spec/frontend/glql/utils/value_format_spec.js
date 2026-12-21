import {
  formatCount,
  formatCountCompact,
  formatCredits,
  formatRatio,
  formatRate,
  formatDuration,
  formatDurationCompact,
  formatterFor,
  axisFormatterFor,
  isAdditiveMetric,
  valueFormatterFor,
  compactValueFormatterFor,
  countUpTargetFor,
  unitFor,
  labelForUnit,
  buildFormatterByLabel,
  buildSharedAxisFormatter,
  formatValueForLabel,
  yAxisTitleFor,
  dimensionAxisTitleFor,
} from '~/glql/utils/value_format';

describe('formatCount', () => {
  it.each`
    value      | expected
    ${0}       | ${'0'}
    ${42}      | ${'42'}
    ${1000}    | ${'1,000'}
    ${1234567} | ${'1,234,567'}
  `('formats $value as $expected', ({ value, expected }) => {
    expect(formatCount(value)).toBe(expected);
  });
});

describe('formatCountCompact', () => {
  it.each`
    value         | expected
    ${0}          | ${'0'}
    ${42}         | ${'42'}
    ${999}        | ${'999'}
    ${1000}       | ${'1K'}
    ${1500}       | ${'1.5K'}
    ${1234}       | ${'1.2K'}
    ${1234567}    | ${'1.2M'}
    ${2500000}    | ${'2.5M'}
    ${'a string'} | ${'a string'}
  `('formats $value as $expected', ({ value, expected }) => {
    expect(formatCountCompact(value)).toBe(expected);
  });

  describe('with maximumFractionDigits', () => {
    it.each`
      value      | digits | expected
      ${1450191} | ${2}   | ${'1.45M'}
      ${1450191} | ${1}   | ${'1.5M'}
      ${2500}    | ${2}   | ${'2.5K'}
    `('formats $value at $digits digits as $expected', ({ value, digits, expected }) => {
      expect(formatCountCompact(value, { maximumFractionDigits: digits })).toBe(expected);
    });
  });

  describe('with lowercaseThousands', () => {
    it.each`
      value         | expected
      ${999}        | ${'999'}
      ${1000}       | ${'1k'}
      ${85600}      | ${'85.6k'}
      ${999999}     | ${'1M'}
      ${2500000}    | ${'2.5M'}
      ${'a sTrInG'} | ${'a sTrInG'}
      ${null}       | ${null}
    `('formats $value as $expected', ({ value, expected }) => {
      expect(formatCountCompact(value, { lowercaseThousands: true })).toBe(expected);
    });
  });
});

describe('formatCredits', () => {
  it.each`
    value                 | expected
    ${0}                  | ${'0'}
    ${0.25}               | ${'0.25'}
    ${18.456416666666666} | ${'18.46'}
    ${41.5}               | ${'41.5'}
    ${2214.77}            | ${'2,214.77'}
  `('formats $value as $expected', ({ value, expected }) => {
    expect(formatCredits(value)).toBe(expected);
  });
});

describe('formatRatio', () => {
  it.each`
    value     | expected
    ${0}      | ${'0'}
    ${3}      | ${'3'}
    ${3.2368} | ${'3.24'}
    ${1234.5} | ${'1,234.5'}
  `('formats $value as $expected', ({ value, expected }) => {
    expect(formatRatio(value)).toBe(expected);
  });
});

describe('formatRate', () => {
  it.each`
    value     | expected
    ${0}      | ${'0%'}
    ${1}      | ${'100%'}
    ${0.5}    | ${'50%'}
    ${0.425}  | ${'42.5%'}
    ${0.001}  | ${'0.1%'}
    ${0.9875} | ${'98.8%'}
  `('formats $value as $expected', ({ value, expected }) => {
    expect(formatRate(value)).toBe(expected);
  });
});

describe('formatDuration', () => {
  it.each`
    seconds  | expected
    ${0}     | ${'0s'}
    ${30}    | ${'30s'}
    ${60}    | ${'1m'}
    ${90}    | ${'1m 30s'}
    ${3600}  | ${'1h'}
    ${3661}  | ${'1h 1m 1s'}
    ${86400} | ${'1d'}
  `('formats $seconds seconds as $expected', ({ seconds, expected }) => {
    expect(formatDuration(seconds)).toBe(expected);
  });
});

describe('formatDurationCompact', () => {
  it.each`
    seconds  | expected
    ${0}     | ${'0s'}
    ${30}    | ${'30s'}
    ${60}    | ${'1min'}
    ${90}    | ${'1.5min'}
    ${2000}  | ${'33.3min'}
    ${3600}  | ${'1h'}
    ${3661}  | ${'1h'}
    ${10000} | ${'2.8h'}
    ${86400} | ${'1d'}
  `('formats $seconds seconds as $expected', ({ seconds, expected }) => {
    expect(formatDurationCompact(seconds)).toBe(expected);
  });
});

describe('formatterFor', () => {
  it.each`
    fieldKey                          | input                | expected
    ${'totalCount'}                   | ${1234}              | ${'1,234'}
    ${'usersCount'}                   | ${42}                | ${'42'}
    ${'shownCount'}                   | ${1801}              | ${'1,801'}
    ${'acceptedCount'}                | ${1}                 | ${'1'}
    ${'rejectedCount'}                | ${567}               | ${'567'}
    ${'suggestionSizeSum'}            | ${500000}            | ${'500,000'}
    ${'acceptanceRate'}               | ${0.75}              | ${'75%'}
    ${'successRate'}                  | ${0.95}              | ${'95%'}
    ${'failureRate'}                  | ${0.04}              | ${'4%'}
    ${'canceledRate'}                 | ${0.01}              | ${'1%'}
    ${'skippedRate'}                  | ${0.001}             | ${'0.1%'}
    ${'throughputCount'}              | ${25}                | ${'25'}
    ${'featuresCount'}                | ${3}                 | ${'3'}
    ${'returningUsersCount'}          | ${1200}              | ${'1,200'}
    ${'previousPeriodUsersCount'}     | ${8}                 | ${'8'}
    ${'duration'}                     | ${3600}              | ${'1h'}
    ${'queuedDuration'}               | ${90}                | ${'1m 30s'}
    ${'durationQuantile'}             | ${3661}              | ${'1h 1m 1s'}
    ${'timeToMergeQuantile'}          | ${250}               | ${'4m 10s'}
    ${'timeToMergeMean'}              | ${90}                | ${'1m 30s'}
    ${'timeToMergeMin'}               | ${30}                | ${'30s'}
    ${'timeToMergeMax'}               | ${3600}              | ${'1h'}
    ${'timeToMergeSum'}               | ${3661}              | ${'1h 1m 1s'}
    ${'completionRate'}               | ${0.6}               | ${'60%'}
    ${'finishedCount'}                | ${789}               | ${'789'}
    ${'durationMean'}                 | ${90}                | ${'1m 30s'}
    ${'durationMin'}                  | ${30}                | ${'30s'}
    ${'durationMax'}                  | ${3600}              | ${'1h'}
    ${'durationSum'}                  | ${3661}              | ${'1h 1m 1s'}
    ${'projectsCount'}                | ${5}                 | ${'5'}
    ${'creditsUsedMin'}               | ${0.25}              | ${'0.25'}
    ${'creditsUsedMax'}               | ${41.36}             | ${'41.36'}
    ${'creditsUsedMean'}              | ${18.456}            | ${'18.46'}
    ${'creditsUsedSum'}               | ${1234.5}            | ${'1,234.5'}
    ${'creditsUsedQuantile'}          | ${19.12}             | ${'19.12'}
    ${'flowTypesCount'}               | ${3}                 | ${'3'}
    ${'joinedUsersCount'}             | ${1200}              | ${'1,200'}
    ${'churnedUsersCount'}            | ${8}                 | ${'8'}
    ${'sessionsCount'}                | ${95}                | ${'95'}
    ${'writeSessionsCount'}           | ${10}                | ${'10'}
    ${'readOnlySessionsCount'}        | ${1200}              | ${'1,200'}
    ${'createdMrCountMin'}            | ${0}                 | ${'0'}
    ${'createdMrCountMax'}            | ${4}                 | ${'4'}
    ${'createdMrCountMean'}           | ${1.5}               | ${'1.5'}
    ${'createdMrCountSum'}            | ${1234}              | ${'1,234'}
    ${'createdMrCountQuantile'}       | ${2}                 | ${'2'}
    ${'mergedMrCountSum'}             | ${37}                | ${'37'}
    ${'closedMrCountSum'}             | ${5}                 | ${'5'}
    ${'openMrCountSum'}               | ${12}                | ${'12'}
    ${'openMrCountMean'}              | ${0.75}              | ${'0.75'}
    ${'creditsPerMergedMrRatio'}      | ${543.351}           | ${'543.35'}
    ${'authorsCount'}                 | ${1234}              | ${'1,234'}
    ${'mergedPerAuthorRatio'}         | ${3.2368}            | ${'3.24'}
    ${'deploymentCount'}              | ${1703}              | ${'1,703'}
    ${'deploymentFrequency'}          | ${6.714285714285714} | ${'6.714'}
    ${'changeFailureRate'}            | ${0.0333}            | ${'3.3%'}
    ${'leadTimeForChangesQuantile'}   | ${18058}             | ${'5h 58s'}
    ${'timeToRestoreServiceQuantile'} | ${3661}              | ${'1h 1m 1s'}
  `(
    'returns a formatter for $fieldKey that maps $input to $expected',
    ({ fieldKey, input, expected }) => {
      expect(formatterFor(fieldKey)(input)).toBe(expected);
    },
  );

  it('returns an identity-string formatter for unknown field keys', () => {
    const formatter = formatterFor('unknownField');
    expect(formatter(123)).toBe('123');
    expect(formatter('hello')).toBe('hello');
  });

  it('renders nullish values as an empty string for unknown field keys', () => {
    const formatter = formatterFor('unknownField');
    expect(formatter(null)).toBe('');
    expect(formatter(undefined)).toBe('');
  });
});

describe('axisFormatterFor', () => {
  it.each`
    fieldKey               | input      | expected
    ${'totalCount'}        | ${2500000} | ${'2.5M'}
    ${'usersCount'}        | ${1500}    | ${'1.5K'}
    ${'shownCount'}        | ${1234}    | ${'1.2K'}
    ${'acceptedCount'}     | ${1234567} | ${'1.2M'}
    ${'rejectedCount'}     | ${999}     | ${'999'}
    ${'suggestionSizeSum'} | ${500000}  | ${'500K'}
  `('uses compact notation for count $fieldKey', ({ fieldKey, input, expected }) => {
    expect(axisFormatterFor(fieldKey)(input)).toBe(expected);
  });

  it.each`
    fieldKey                  | input    | expected
    ${'successRate'}          | ${0.819} | ${'81.9%'}
    ${'durationQuantile'}     | ${10000} | ${'2.8h'}
    ${'timeToMergeQuantile'}  | ${10000} | ${'2.8h'}
    ${'duration'}             | ${3661}  | ${'1h'}
    ${'queuedDuration'}       | ${90}    | ${'1.5min'}
    ${'mergedPerAuthorRatio'} | ${12500} | ${'12.5K'}
  `('uses the unit-specific axis formatter for $fieldKey', ({ fieldKey, input, expected }) => {
    expect(axisFormatterFor(fieldKey)(input)).toBe(expected);
  });

  it('falls through to identity for unknown field keys', () => {
    expect(axisFormatterFor('unknownField')(123)).toBe('123');
  });
});

describe('isAdditiveMetric', () => {
  it.each`
    metric                                                        | additive
    ${{ key: 'totalCount' }}                                      | ${true}
    ${{ key: 'usersCount' }}                                      | ${false}
    ${{ key: 'writeSessionsCount' }}                              | ${false}
    ${{ key: 'returningUsersCount' }}                             | ${false}
    ${{ key: 'authorsCount' }}                                    | ${false}
    ${{ key: 'Users', field: 'usersCount' }}                      | ${false}
    ${{ key: 'creditsUsedSum' }}                                  | ${true}
    ${{ key: 'deploymentCount' }}                                 | ${true}
    ${{ key: 'mergedPerAuthorRatio' }}                            | ${false}
    ${{ key: 'minutesCount' }}                                    | ${true}
    ${{ key: 'createdMrCountMean' }}                              | ${false}
    ${{ key: 'createdMrCountMax' }}                               | ${false}
    ${{ key: 'meanCreatedMrCount' }}                              | ${false}
    ${{ key: 'maxSessionsSum' }}                                  | ${false}
    ${{ key: 'durationQuantile', parameters: { quantile: 0.5 } }} | ${false}
    ${{ key: 'creditsPerMergedMrRatio' }}                         | ${false}
    ${{ key: 'successRate' }}                                     | ${false}
    ${{ key: 'Credits', field: 'creditsUsedSum' }}                | ${true}
    ${{ key: 'Spend', field: 'creditsUsedMean' }}                 | ${false}
    ${undefined}                                                  | ${false}
  `('returns $additive for $metric', ({ metric, additive }) => {
    expect(isAdditiveMetric(metric)).toBe(additive);
  });
});

describe('valueFormatterFor', () => {
  const metric = (key, extra = {}) => ({ key, name: key, label: key, type: 'metric', ...extra });

  it.each`
    fieldKey              | value    | expected
    ${'totalCount'}       | ${1234}  | ${'1,234'}
    ${'acceptanceRate'}   | ${0.735} | ${'73.5%'}
    ${'durationQuantile'} | ${3661}  | ${'1h 1m 1s'}
    ${'somethingCustom'}  | ${1234}  | ${'1234'}
  `('formats $fieldKey as $expected', ({ fieldKey, value, expected }) => {
    expect(valueFormatterFor(metric(fieldKey))(value)).toBe(expected);
  });

  it('resolves through the base field key of an aliased metric', () => {
    expect(valueFormatterFor(metric('p50', { field: 'durationQuantile' }))(3661)).toBe('1h 1m 1s');
  });
});

describe('compactValueFormatterFor', () => {
  const metric = (key, extra = {}) => ({ key, name: key, label: key, type: 'metric', ...extra });

  it.each`
    fieldKey                  | value      | expected
    ${'totalCount'}           | ${999}     | ${'999'}
    ${'totalCount'}           | ${1450191} | ${'1.45M'}
    ${'creditsUsedSum'}       | ${2500}    | ${'2.5K'}
    ${'acceptanceRate'}       | ${0.735}   | ${'73.5%'}
    ${'durationQuantile'}     | ${3661}    | ${'1h'}
    ${'timeToMergeQuantile'}  | ${90}      | ${'1.5min'}
    ${'mergedPerAuthorRatio'} | ${3.2368}  | ${'3.24'}
    ${'somethingCustom'}      | ${1234}    | ${'1234'}
  `('formats $fieldKey value $value as $expected', ({ fieldKey, value, expected }) => {
    expect(compactValueFormatterFor(metric(fieldKey))(value)).toBe(expected);
  });

  it('resolves through the base field key of an aliased metric', () => {
    expect(compactValueFormatterFor(metric('p50', { field: 'durationQuantile' }))(3661)).toBe('1h');
  });
});

describe('countUpTargetFor', () => {
  const metric = (key) => ({ key, name: key, type: 'metric' });

  it.each`
    key                       | compact  | input                 | value     | decimalPlaces
    ${'totalCount'}           | ${false} | ${1500}               | ${1500}   | ${0}
    ${'totalCount'}           | ${false} | ${3.4567891}          | ${3.457}  | ${3}
    ${'totalCount'}           | ${false} | ${1.0005}             | ${1.001}  | ${3}
    ${'totalCount'}           | ${false} | ${2182.2000000000003} | ${2182.2} | ${1}
    ${'totalCount'}           | ${false} | ${2.9999}             | ${3}      | ${0}
    ${'creditsUsedSum'}       | ${false} | ${1.005}              | ${1.01}   | ${2}
    ${'creditsUsedSum'}       | ${false} | ${786.1099999}        | ${786.11} | ${2}
    ${'totalCount'}           | ${true}  | ${3.4567}             | ${3.46}   | ${2}
    ${'creditsUsedSum'}       | ${true}  | ${41.5}               | ${41.5}   | ${1}
    ${'mergedPerAuthorRatio'} | ${false} | ${3.2368}             | ${3.24}   | ${2}
  `(
    'rounds $input for $key (compact: $compact) to $value with $decimalPlaces decimals',
    ({ key, compact, input, value, decimalPlaces }) => {
      expect(countUpTargetFor(metric(key), { compact })(input)).toEqual({ value, decimalPlaces });
    },
  );

  it('rounds to the number the formatter shows', () => {
    const { value, decimalPlaces } = countUpTargetFor(metric('totalCount'))(1.0005);

    expect(value.toFixed(decimalPlaces)).toBe(formatCount(1.0005));
  });

  it('resolves an aliased metric by its base field', () => {
    const aliased = { key: 'total', name: 'total', type: 'metric', field: 'totalCount' };

    expect(countUpTargetFor(aliased)(3.4567891)).toEqual({ value: 3.457, decimalPlaces: 3 });
  });

  it('never counts up to a negative zero', () => {
    expect(Object.is(countUpTargetFor(metric('totalCount'))(-0.0001).value, 0)).toBe(true);
  });

  it.each`
    case                    | key                   | input
    ${'a rate'}             | ${'acceptanceRate'}   | ${0.735}
    ${'a duration'}         | ${'durationQuantile'} | ${3661}
    ${'an unknown unit'}    | ${'custom'}           | ${1234}
    ${'a missing value'}    | ${'totalCount'}       | ${null}
    ${'a string value'}     | ${'totalCount'}       | ${'1234'}
    ${'a non-finite value'} | ${'totalCount'}       | ${Infinity}
  `('returns null for $case', ({ key, input }) => {
    expect(countUpTargetFor(metric(key))(input)).toBeNull();
  });
});

describe('unitFor', () => {
  it.each`
    fieldKey                          | expected
    ${'totalCount'}                   | ${'count'}
    ${'usersCount'}                   | ${'count'}
    ${'suggestionSizeSum'}            | ${'count'}
    ${'acceptanceRate'}               | ${'rate'}
    ${'failureRate'}                  | ${'rate'}
    ${'throughputCount'}              | ${'count'}
    ${'featuresCount'}                | ${'count'}
    ${'returningUsersCount'}          | ${'count'}
    ${'previousPeriodUsersCount'}     | ${'count'}
    ${'duration'}                     | ${'duration'}
    ${'durationQuantile'}             | ${'duration'}
    ${'timeToMergeQuantile'}          | ${'duration'}
    ${'timeToMergeMean'}              | ${'duration'}
    ${'timeToMergeMin'}               | ${'duration'}
    ${'timeToMergeMax'}               | ${'duration'}
    ${'timeToMergeSum'}               | ${'duration'}
    ${'completionRate'}               | ${'rate'}
    ${'finishedCount'}                | ${'count'}
    ${'durationMean'}                 | ${'duration'}
    ${'durationMin'}                  | ${'duration'}
    ${'durationMax'}                  | ${'duration'}
    ${'durationSum'}                  | ${'duration'}
    ${'projectsCount'}                | ${'count'}
    ${'sessionsCount'}                | ${'count'}
    ${'writeSessionsCount'}           | ${'count'}
    ${'readOnlySessionsCount'}        | ${'count'}
    ${'creditsUsedMin'}               | ${'credits'}
    ${'creditsUsedMax'}               | ${'credits'}
    ${'creditsUsedMean'}              | ${'credits'}
    ${'creditsUsedSum'}               | ${'credits'}
    ${'creditsUsedQuantile'}          | ${'credits'}
    ${'authorsCount'}                 | ${'count'}
    ${'mergedPerAuthorRatio'}         | ${'ratio'}
    ${'deploymentCount'}              | ${'count'}
    ${'deploymentFrequency'}          | ${'count'}
    ${'changeFailureRate'}            | ${'rate'}
    ${'leadTimeForChangesQuantile'}   | ${'duration'}
    ${'timeToRestoreServiceQuantile'} | ${'duration'}
  `('maps $fieldKey to unit $expected', ({ fieldKey, expected }) => {
    expect(unitFor(fieldKey)).toBe(expected);
  });

  it('returns null for unknown field keys', () => {
    expect(unitFor('unknownField')).toBeNull();
  });
});

describe('labelForUnit', () => {
  it.each`
    unit          | expected
    ${'count'}    | ${'Count'}
    ${'credits'}  | ${'Credits'}
    ${'ratio'}    | ${'Ratio'}
    ${'rate'}     | ${'Percentage'}
    ${'duration'} | ${'Duration'}
  `('maps $unit to $expected', ({ unit, expected }) => {
    expect(labelForUnit(unit)).toBe(expected);
  });

  it('returns an empty string for unknown units', () => {
    expect(labelForUnit('unknown')).toBe('');
  });

  it('returns an empty string for null', () => {
    expect(labelForUnit(null)).toBe('');
  });
});

describe('buildFormatterByLabel', () => {
  const TOTAL_COUNT = { key: 'totalCount', label: 'Total count' };
  const ACCEPTANCE_RATE = { key: 'acceptanceRate', label: 'Acceptance rate' };

  it('returns a map of label to cell formatter', () => {
    const map = buildFormatterByLabel([TOTAL_COUNT, ACCEPTANCE_RATE]);

    expect(map['Total count'](1234)).toBe('1,234');
    expect(map['Acceptance rate'](0.75)).toBe('75%');
  });

  it('resolves an aliased field to the canonical formatter', () => {
    const aliased = { key: 'p50', field: 'durationQuantile', label: 'Duration P50' };
    const map = buildFormatterByLabel([aliased]);

    expect(map['Duration P50'](3661)).toBe('1h 1m 1s');
  });

  it('keys an unaliased parameterised metric by its parameterised label', () => {
    const quantile = {
      key: 'durationQuantile',
      field: 'durationQuantile',
      label: 'Duration quantile',
      parameters: { quantile: 0.5 },
    };
    const map = buildFormatterByLabel([quantile]);

    expect(Object.keys(map)).toEqual(['Duration quantile (0.5)']);
    expect(map['Duration quantile (0.5)'](3661)).toBe('1h 1m 1s');
  });

  it('keeps two unaliased quantiles of the same base field on distinct keys', () => {
    const p50 = {
      key: 'durationQuantile',
      field: 'durationQuantile',
      label: 'Duration quantile',
      parameters: { quantile: 0.5 },
    };
    const p95 = {
      key: 'durationQuantile',
      field: 'durationQuantile',
      label: 'Duration quantile',
      parameters: { quantile: 0.95 },
    };
    const map = buildFormatterByLabel([p50, p95]);

    expect(Object.keys(map)).toEqual(['Duration quantile (0.5)', 'Duration quantile (0.95)']);
    expect(map['Duration quantile (0.5)'](3661)).toBe('1h 1m 1s');
    expect(map['Duration quantile (0.95)'](90)).toBe('1m 30s');
  });

  it('returns an empty object for an empty metrics list', () => {
    expect(buildFormatterByLabel([])).toEqual({});
  });
});

describe('formatValueForLabel', () => {
  const formatterByLabel = buildFormatterByLabel([
    { key: 'totalCount', label: 'Total count' },
    { key: 'acceptanceRate', label: 'Acceptance rate' },
  ]);

  it('applies the correct formatter for a known label', () => {
    expect(formatValueForLabel(formatterByLabel, 'Total count', 1234)).toBe('1,234');
    expect(formatValueForLabel(formatterByLabel, 'Acceptance rate', 0.75)).toBe('75%');
  });

  it('falls back to identity formatting for an unknown label', () => {
    expect(formatValueForLabel(formatterByLabel, 'Unknown', 42)).toBe('42');
  });

  it('renders null as an empty string for an unknown label', () => {
    expect(formatValueForLabel(formatterByLabel, 'Unknown', null)).toBe('');
  });
});

describe('buildSharedAxisFormatter', () => {
  describe('when all metrics share the same unit', () => {
    let formatter;

    beforeEach(() => {
      const metrics = [
        { key: 'shownCount', label: 'Shown' },
        { key: 'acceptedCount', label: 'Accepted' },
      ];
      formatter = buildSharedAxisFormatter(metrics);
    });

    it('returns a formatter', () => {
      expect(formatter).not.toBeNull();
      expect(formatter(2500000)).toBe('2.5M');
    });
  });

  describe('when metrics have mixed units', () => {
    let metrics;

    beforeEach(() => {
      metrics = [
        { key: 'totalCount', label: 'Total count' },
        { key: 'acceptanceRate', label: 'Acceptance rate' },
      ];
    });

    it('returns null', () => {
      expect(buildSharedAxisFormatter(metrics)).toBeNull();
    });
  });

  describe('when any metric has an unknown unit', () => {
    let metrics;

    beforeEach(() => {
      metrics = [
        { key: 'totalCount', label: 'Total count' },
        { key: 'unknownField', label: 'Unknown' },
      ];
    });

    it('returns null', () => {
      expect(buildSharedAxisFormatter(metrics)).toBeNull();
    });
  });

  it('returns a formatter for aliased fields that share the same unit', () => {
    const metrics = [
      { key: 'p50', field: 'durationQuantile', label: 'Duration P50' },
      { key: 'p95', field: 'durationQuantile', label: 'Duration P95' },
    ];
    const formatter = buildSharedAxisFormatter(metrics);

    expect(formatter).not.toBeNull();
    expect(formatter(10000)).toBe('2.8h');
  });

  it('returns null for an empty metrics list', () => {
    expect(buildSharedAxisFormatter([])).toBeNull();
  });
});

describe('yAxisTitleFor', () => {
  it('returns the metric label for a single metric', () => {
    const metrics = [{ key: 'totalCount', label: 'Total count' }];

    expect(yAxisTitleFor(metrics)).toBe('Total count');
  });

  it('returns the parameterised label for a single unaliased parameterised metric', () => {
    const metrics = [
      {
        key: 'durationQuantile',
        field: 'durationQuantile',
        label: 'Duration quantile',
        parameters: { quantile: 0.5 },
      },
    ];

    expect(yAxisTitleFor(metrics)).toBe('Duration quantile (0.5)');
  });

  it('returns the alias label as-is for a single aliased parameterised metric', () => {
    const metrics = [
      {
        key: 'p50',
        field: 'durationQuantile',
        label: 'Duration P50',
        parameters: { quantile: 0.5 },
      },
    ];

    expect(yAxisTitleFor(metrics)).toBe('Duration P50');
  });

  describe('when multiple metrics share the same unit', () => {
    let metrics;

    beforeEach(() => {
      metrics = [
        { key: 'shownCount', label: 'Shown' },
        { key: 'acceptedCount', label: 'Accepted' },
        { key: 'rejectedCount', label: 'Rejected' },
      ];
    });

    it('returns the unit label', () => {
      expect(yAxisTitleFor(metrics)).toBe('Count');
    });
  });

  it('returns the unit label for rate metrics', () => {
    const metrics = [
      { key: 'successRate', label: 'Success rate' },
      { key: 'failureRate', label: 'Failure rate' },
    ];

    expect(yAxisTitleFor(metrics)).toBe('Percentage');
  });

  describe('when metrics have mixed units', () => {
    let metrics;

    beforeEach(() => {
      metrics = [
        { key: 'totalCount', label: 'Total count' },
        { key: 'acceptanceRate', label: 'Acceptance rate' },
      ];
    });

    it('returns an empty string', () => {
      expect(yAxisTitleFor(metrics)).toBe('');
    });
  });

  describe('when any metric has an unknown unit', () => {
    let metrics;

    beforeEach(() => {
      metrics = [
        { key: 'totalCount', label: 'Total count' },
        { key: 'unknownField', label: 'Unknown' },
      ];
    });

    it('returns an empty string', () => {
      expect(yAxisTitleFor(metrics)).toBe('');
    });
  });

  it('returns the metric label for a single metric with an unknown unit', () => {
    const metrics = [{ key: 'unknownField', label: 'Unknown thing' }];

    expect(yAxisTitleFor(metrics)).toBe('Unknown thing');
  });

  it('returns the unit label for aliased metrics that share the same unit', () => {
    const metrics = [
      { key: 'p50', field: 'durationQuantile', label: 'Duration P50' },
      { key: 'p95', field: 'durationQuantile', label: 'Duration P95' },
    ];

    expect(yAxisTitleFor(metrics)).toBe('Duration');
  });

  it('returns an empty string for an empty metrics list', () => {
    expect(yAxisTitleFor([])).toBe('');
  });
});

describe('dimensionAxisTitleFor', () => {
  it('combines both dimension labels as "primary by secondary"', () => {
    const primary = { key: 'language', label: 'Language' };
    const secondary = { key: 'ideName', label: 'IDE name' };

    expect(dimensionAxisTitleFor(primary, secondary)).toBe('Language by IDE name');
  });
});
