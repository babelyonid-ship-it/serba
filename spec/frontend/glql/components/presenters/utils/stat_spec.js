import {
  isWindowMetric,
  positiveDirectionFor,
  statPresentationFor,
} from '~/glql/components/presenters/utils/stat';

const metric = (key, extra = {}) => ({ key, name: key, label: key, type: 'metric', ...extra });

const DEFAULTS = {
  title: '',
  unit: null,
  description: null,
  metaText: null,
  metaIcon: null,
  metaTooltip: '',
  titleIcon: null,
  variant: 'neutral',
};

describe('statPresentationFor', () => {
  describe('defaults derived from the metric', () => {
    it.each`
      source               | fieldKey                          | expected
      ${'CodeSuggestions'} | ${'acceptanceRate'}               | ${'Ratio of accepted to shown suggestions.'}
      ${'CodeSuggestions'} | ${'acceptedCount'}                | ${'Number of accepted suggestions.'}
      ${'AiUsageEvents'}   | ${'featuresCount'}                | ${'Number of unique features used.'}
      ${'Pipelines'}       | ${'failureRate'}                  | ${'Ratio of failed pipelines to finished pipelines.'}
      ${'Pipelines'}       | ${'durationQuantile'}             | ${'Pipeline duration quantile, in seconds.'}
      ${'MergeRequests'}   | ${'timeToMergeQuantile'}          | ${'Time from creation to merge, in seconds.'}
      ${'MergeRequests'}   | ${'timeToMergeMean'}              | ${'Average time from creation to merge, in seconds.'}
      ${'Pipelines'}       | ${'durationSum'}                  | ${'Total duration of all pipelines, in seconds.'}
      ${'Contributions'}   | ${'usersCount'}                   | ${'Number of unique contributors.'}
      ${'DuoWorkflows'}    | ${'creditsUsedSum'}               | ${'Total credits used by all flows.'}
      ${'DuoWorkflows'}    | ${'projectsCount'}                | ${'Number of unique projects.'}
      ${'DuoWorkflows'}    | ${'createdMrCountSum'}            | ${'Total merge requests created by all flows.'}
      ${'DuoWorkflows'}    | ${'openMrCountSum'}               | ${'Total open merge requests created by all flows.'}
      ${'DuoWorkflows'}    | ${'creditsPerMergedMrRatio'}      | ${'Credits used per merge request created by a flow and later merged.'}
      ${'DuoWorkflows'}    | ${'joinedUsersCount'}             | ${'Number of unique users who ran a flow in this period but not in the previous one.'}
      ${'DuoToolCalls'}    | ${'successRate'}                  | ${'Ratio of successful to total tool calls.'}
      ${'DuoToolCalls'}    | ${'usersCount'}                   | ${'Number of unique users.'}
      ${'DuoToolCalls'}    | ${'sessionsCount'}                | ${'Number of unique chat sessions with at least one matching tool call.'}
      ${'DuoToolCalls'}    | ${'writeSessionsCount'}           | ${'Number of unique chat sessions with at least one matching write tool call.'}
      ${'DuoToolCalls'}    | ${'readOnlySessionsCount'}        | ${'Number of unique chat sessions that called only read tools.'}
      ${'MergeRequests'}   | ${'acceptanceRate'}               | ${'Share of merge requests that were merged.'}
      ${'MergeRequests'}   | ${'authorsCount'}                 | ${'Number of unique merge request authors.'}
      ${'MergeRequests'}   | ${'mergedPerAuthorRatio'}         | ${'Merged merge requests per author of a merged merge request.'}
      ${'CodeSuggestions'} | ${'suggestionSizeSum'}            | ${'Total volume of suggestions, optionally filtered by status.'}
      ${'Dora'}            | ${'deploymentCount'}              | ${'Number of deployments.'}
      ${'Dora'}            | ${'deploymentFrequency'}          | ${'Average number of deployments per day.'}
      ${'Dora'}            | ${'changeFailureRate'}            | ${'Incidents per deployment.'}
      ${'Dora'}            | ${'leadTimeForChangesQuantile'}   | ${'Time from merge to deploy, in seconds.'}
      ${'Dora'}            | ${'timeToRestoreServiceQuantile'} | ${'Time an incident stays open, in seconds.'}
    `('derives the description of $fieldKey in $source', ({ source, fieldKey, expected }) => {
      expect(statPresentationFor(source, metric(fieldKey)).description).toBe(expected);
    });

    // The reason the map is keyed by data source: one metric name, a different subject
    // in each source.
    it.each`
      source               | expected
      ${'CodeSuggestions'} | ${'Total number of suggestions.'}
      ${'AiUsageEvents'}   | ${'Total number of events, optionally filtered by event.'}
      ${'Pipelines'}       | ${'Total number of pipelines, including in-progress ones, optionally filtered by source and status.'}
      ${'MergeRequests'}   | ${'Total number of merge requests.'}
      ${'Contributions'}   | ${'Total number of contributions.'}
      ${'DuoWorkflows'}    | ${'Total number of flows, optionally filtered by status.'}
      ${'DuoToolCalls'}    | ${'Total number of tool calls.'}
      ${'Dora'}            | ${'Total number of daily DORA metric records.'}
    `('describes totalCount as $expected in $source', ({ source, expected }) => {
      expect(statPresentationFor(source, metric('totalCount')).description).toBe(expected);
    });

    it('derives the description of an aliased metric from its base field key', () => {
      const aliased = metric('p50', { field: 'durationQuantile', parameters: { quantile: 0.5 } });

      expect(statPresentationFor('Pipelines', aliased).description).toBe(
        'Pipeline duration quantile, in seconds.',
      );
    });

    it('has no derived description for a metric another source registers', () => {
      expect(statPresentationFor('Pipelines', metric('acceptanceRate')).description).toBeNull();
    });

    describe.each([undefined, '', 'SomethingCustom'])('when the source is %p', (source) => {
      let description;

      beforeEach(() => {
        ({ description } = statPresentationFor(source, metric('totalCount')));
      });

      it('has no derived description', () => {
        expect(description).toBeNull();
      });
    });

    it('has no derived description for an unregistered metric', () => {
      expect(
        statPresentationFor('CodeSuggestions', metric('somethingCustom')).description,
      ).toBeNull();
    });

    it('leaves every prop other than the description to the container or the config', () => {
      expect(statPresentationFor('CodeSuggestions', metric('somethingCustom'))).toEqual(DEFAULTS);
    });

    describe('when there is no metric yet', () => {
      it('returns the defaults', () => {
        expect(statPresentationFor('CodeSuggestions', undefined)).toEqual(DEFAULTS);
      });
    });

    describe.each([undefined, null])('when displayConfig is %p', (displayConfig) => {
      let result;

      beforeEach(() => {
        result = statPresentationFor('CodeSuggestions', metric('somethingCustom'), displayConfig);
      });

      it('returns the defaults', () => {
        expect(result).toEqual(DEFAULTS);
      });
    });
  });

  describe('displayConfig overrides', () => {
    it.each`
      key              | value
      ${'title'}       | ${'DAP users'}
      ${'unit'}        | ${'resolved'}
      ${'description'} | ${'Users with a Duo seat'}
      ${'metaText'}    | ${'+140 vs prior'}
      ${'metaIcon'}    | ${'arrow-up'}
      ${'titleIcon'}   | ${'users'}
      ${'variant'}     | ${'success'}
    `('lets displayConfig.$key override the default', ({ key, value }) => {
      expect(
        statPresentationFor('CodeSuggestions', metric('totalCount'), { [key]: value }),
      ).toMatchObject({
        [key]: value,
      });
    });

    describe('when the block also sets metaText', () => {
      // GlSingleStat hangs the tooltip off the meta badge, which it only renders with metaText.
      let presentation;

      beforeEach(() => {
        presentation = statPresentationFor('CodeSuggestions', metric('totalCount'), {
          metaText: '+140 vs prior',
          metaTooltip: 'Compared with the previous 30 days',
        });
      });

      it('keeps metaTooltip', () => {
        expect(presentation.metaTooltip).toBe('Compared with the previous 30 days');
      });
    });

    describe('when the block sets no metaText', () => {
      let presentation;

      beforeEach(() => {
        presentation = statPresentationFor('CodeSuggestions', metric('totalCount'), {
          metaTooltip: 'Compared with the previous 30 days',
        });
      });

      it('drops metaTooltip', () => {
        expect(presentation.metaTooltip).toBe('');
      });
    });

    it('takes an explicit description over the derived copy', () => {
      const presentation = statPresentationFor('CodeSuggestions', metric('acceptanceRate'), {
        description: 'Custom copy',
      });

      expect(presentation.description).toBe('Custom copy');
    });

    describe('when the override is empty', () => {
      let presentation;

      beforeEach(() => {
        presentation = statPresentationFor('CodeSuggestions', metric('acceptanceRate'), {
          description: '',
        });
      });

      it('suppresses the derived description', () => {
        expect(presentation.description).toBe('');
      });
    });

    it('coerces a value that YAML parsed as a number', () => {
      expect(
        statPresentationFor('CodeSuggestions', metric('totalCount'), { title: 2026 }).title,
      ).toBe('2026');
    });

    // Returned as authored so the presenter can reject it as a GLQL block error rather
    // than silently rendering a stat the block did not ask for.
    it('returns an unsupported variant unchanged', () => {
      expect(
        statPresentationFor('CodeSuggestions', metric('totalCount'), { variant: 'nonsense' })
          .variant,
      ).toBe('nonsense');
    });
  });
});

describe('positiveDirectionFor', () => {
  it.each`
    source               | fieldKey                          | expected
    ${'CodeSuggestions'} | ${'totalCount'}                   | ${'up'}
    ${'CodeSuggestions'} | ${'acceptanceRate'}               | ${'up'}
    ${'CodeSuggestions'} | ${'rejectedCount'}                | ${'down'}
    ${'Pipelines'}       | ${'successRate'}                  | ${'up'}
    ${'Pipelines'}       | ${'failureRate'}                  | ${'down'}
    ${'Pipelines'}       | ${'durationQuantile'}             | ${'down'}
    ${'MergeRequests'}   | ${'timeToMergeQuantile'}          | ${'down'}
    ${'DuoWorkflows'}    | ${'creditsUsedSum'}               | ${null}
    ${'DuoWorkflows'}    | ${'churnedUsersCount'}            | ${'down'}
    ${'DuoWorkflows'}    | ${'closedMrCountSum'}             | ${'down'}
    ${'DuoWorkflows'}    | ${'createdMrCountSum'}            | ${'up'}
    ${'DuoWorkflows'}    | ${'openMrCountSum'}               | ${'up'}
    ${'DuoWorkflows'}    | ${'creditsPerMergedMrRatio'}      | ${'down'}
    ${'MergeRequests'}   | ${'acceptanceRate'}               | ${'up'}
    ${'Dora'}            | ${'deploymentFrequency'}          | ${'up'}
    ${'Dora'}            | ${'changeFailureRate'}            | ${'down'}
    ${'Dora'}            | ${'leadTimeForChangesQuantile'}   | ${'down'}
    ${'Dora'}            | ${'timeToRestoreServiceQuantile'} | ${'down'}
    ${'MergeRequests'}   | ${'mergedPerAuthorRatio'}         | ${'up'}
    ${'DuoWorkflows'}    | ${'mergedPerAuthorRatio'}         | ${null}
    ${'CodeSuggestions'} | ${'somethingCustom'}              | ${null}
  `('returns $expected for $fieldKey in $source', ({ source, fieldKey, expected }) => {
    expect(positiveDirectionFor(source, metric(fieldKey))).toBe(expected);
  });

  describe('when the source registers no override', () => {
    it('falls back to the unit default', () => {
      expect(positiveDirectionFor('MergeRequests', metric('rejectedCount'))).toBe('up');
    });
  });

  it('resolves through the base field key of an aliased metric', () => {
    expect(positiveDirectionFor('Pipelines', metric('p50', { field: 'durationQuantile' }))).toBe(
      'down',
    );
  });
});

describe('isWindowMetric', () => {
  it.each`
    source               | fieldKey                      | expected
    ${'DuoWorkflows'}    | ${'churnedUsersCount'}        | ${true}
    ${'DuoWorkflows'}    | ${'joinedUsersCount'}         | ${true}
    ${'DuoWorkflows'}    | ${'returningUsersCount'}      | ${true}
    ${'DuoWorkflows'}    | ${'previousPeriodUsersCount'} | ${true}
    ${'AiUsageEvents'}   | ${'returningUsersCount'}      | ${true}
    ${'AiUsageEvents'}   | ${'previousPeriodUsersCount'} | ${true}
    ${'DuoWorkflows'}    | ${'usersCount'}               | ${false}
    ${'CodeSuggestions'} | ${'totalCount'}               | ${false}
    ${''}                | ${'churnedUsersCount'}        | ${false}
  `('returns $expected for $fieldKey in $source', ({ source, fieldKey, expected }) => {
    expect(isWindowMetric(source, metric(fieldKey))).toBe(expected);
  });

  it('resolves through the base field key of an aliased metric', () => {
    expect(
      isWindowMetric('DuoWorkflows', metric('Did not return', { field: 'churnedUsersCount' })),
    ).toBe(true);
  });
});
