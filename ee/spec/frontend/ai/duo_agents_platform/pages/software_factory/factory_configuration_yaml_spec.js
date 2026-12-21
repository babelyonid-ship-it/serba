import {
  buildTemplate,
  disableStage,
  enableStage,
  findDefaultFlowId,
  findNextEnabledStage,
  findUnusedStatus,
  parseFactoryConfiguration,
  runsFlow,
  updateFactoryDetails,
  updatePlanApprovedStatus,
  updateReview,
  updateStage,
} from 'ee/ai/duo_agents_platform/pages/software_factory/factory_configuration_yaml';

// The example of ADR 003, with a flow chosen for Build.
const configuration = `schema: 2
name: My factory
description: The factory for our product's projects
visibility: restricted

# Read by the flows of the factory, and by Sync.
status:
  triage: Start
  plan: Planning breakdown
  build: In dev
  verify: Verifying
  review: In review
  plan_approved: Ready for development

stages:
  triage:
    enabled: true
    metadata:
      marker_label: built-with-sf
      milestone: '^\\d+\\.\\d+$'
      plan_check:
        max_age_hours: 48
  plan:
    enabled: true
  build:
    enabled: true
    flow: 414
  verify:
    enabled: true
    manual: true
  review:
    enabled: true
    max_fix_runs: 3
`;

const changedLines = (before, after) => {
  const beforeLines = before.split('\n');

  return after
    .split('\n')
    .map((line, index) => ({ before: beforeLines[index], after: line }))
    .filter((pair) => pair.before !== pair.after);
};

const stageOf = (content, name) =>
  parseFactoryConfiguration(content).stages.find((stage) => stage.name === name);

describe('factory_configuration_yaml', () => {
  describe('parseFactoryConfiguration', () => {
    describe('with a valid file', () => {
      let result;

      beforeEach(() => {
        result = parseFactoryConfiguration(configuration);
      });

      it('reads the top-level keys and the plan_approved status', () => {
        expect(result).toMatchObject({
          error: null,
          schema: 2,
          name: 'My factory',
          description: "The factory for our product's projects",
          visibility: 'restricted',
          planApprovedStatus: 'Ready for development',
        });
      });

      it('reads all six stages in order', () => {
        expect(result.stages.map(({ name }) => name)).toEqual([
          'triage',
          'plan',
          'build',
          'verify',
          'review',
          'ship',
        ]);
      });

      it('reads an enabled stage with its metadata', () => {
        expect(result.stages[0]).toEqual({
          name: 'triage',
          enabled: true,
          status: 'Start',
          manual: false,
          checkpoint: false,
          flow: null,
          markMergeRequestsReady: false,
          metadata: {
            marker_label: 'built-with-sf',
            milestone: '^\\d+\\.\\d+$',
            plan_check: { max_age_hours: 48 },
          },
        });
      });

      it('reads the flow of a stage', () => {
        expect(result.stages[2]).toMatchObject({ name: 'build', flow: 414 });
      });

      it('reads mark_merge_requests_ready', () => {
        expect(
          stageOf('schema: 2\nstages:\n  build:\n    mark_merge_requests_ready: true\n', 'build'),
        ).toMatchObject({ markMergeRequestsReady: true });
      });

      it('reads a manual stage', () => {
        expect(result.stages[3]).toMatchObject({
          name: 'verify',
          enabled: true,
          manual: true,
          checkpoint: false,
        });
      });

      it('gives Review a checkpoint by default', () => {
        expect(result.stages[4]).toMatchObject({
          name: 'review',
          checkpoint: true,
        });
      });

      it('reads a stage the file leaves out as not enabled', () => {
        expect(result.stages[5]).toMatchObject({
          name: 'ship',
          enabled: false,
          status: '',
        });
      });

      it('reads the review settings from stages.review', () => {
        expect(result.review).toEqual({ reviewer: '', maxFixRuns: 3 });
      });
    });

    it('reads a checkpoint on a stage other than Review', () => {
      expect(
        stageOf('schema: 2\nstages:\n  build:\n    checkpoint: true\n', 'build'),
      ).toMatchObject({ checkpoint: true });
    });

    it('reads a status of a stage that is not enabled', () => {
      expect(stageOf('schema: 2\nstatus:\n  ship: Done\n', 'ship')).toMatchObject({
        enabled: false,
        status: 'Done',
      });
    });

    it('does not read a top-level review key', () => {
      expect(parseFactoryConfiguration('schema: 2\nreview:\n  max_fix_runs: 5\n').review).toEqual({
        reviewer: '',
        maxFixRuns: null,
      });
    });

    it.each([
      ['no status or stages block', 'schema: 2\nname: x\n'],
      ['an empty stages block', 'schema: 2\nstages:\n'],
      ['nothing but comments', '# nothing here yet\n'],
      ['an empty mapping', '{}\n'],
      ['no content at all', null],
    ])('reads a file with %s as no stage enabled', (_, content) => {
      const { error, stages } = parseFactoryConfiguration(content);

      expect(error).toBe(null);
      expect(stages.every(({ enabled }) => !enabled)).toBe(true);
    });

    it.each([
      ['no schema', 'factory: x\nstatus:\n  build: In dev\n'],
      ['schema 1', 'schema: 1\nname: x\n'],
      ['a schema that is not a number', "schema: '2'\nname: x\n"],
      ['a later schema', 'schema: 3\nname: x\n'],
    ])('returns an error for a file with %s, so it is not edited in place', (_, content) => {
      const result = parseFactoryConfiguration(content);

      expect(result.error).toMatch(/not a `schema: 2` file/);
      expect(result.stages).toEqual([]);
    });

    it.each([
      ['invalid YAML', 'stages: [', /Flow sequence/],
      ['a scalar document', 'just text', /must be a mapping/],
      [
        'a status block that is not a mapping',
        'schema: 2\nstatus: Start\n',
        /`status` key .* mapping/,
      ],
      [
        'a stages block that is not a mapping',
        'schema: 2\nstages: none\n',
        /`stages` key .* mapping/,
      ],
      [
        'a stage holding something other than settings',
        'schema: 2\nstages:\n  build: a note\n',
        /`stages.build` key .* mapping/,
      ],
      [
        'a status that is not a name',
        'schema: 2\nstatus:\n  build: 2026\n',
        /`status.build` key .* name of a status/,
      ],
      [
        'a plan_approved status that is not a name',
        'schema: 2\nstatus:\n  plan_approved: 3\n',
        /`status.plan_approved` key .* name of a status/,
      ],
      [
        'a stage that is an alias',
        'schema: 2\ndefaults: &d\n  enabled: true\nstages:\n  build: *d\n',
        /`stages` key .* anchor or alias/,
      ],
      [
        'a stage that an alias points at',
        'schema: 2\nstages:\n  build: &d\n    enabled: true\n  verify: *d\n',
        /`stages` key .* anchor or alias/,
      ],
      [
        'a name that is an alias',
        'schema: 2\nother: &n x\nname: *n\n',
        /`name` key .* anchor or alias/,
      ],
      [
        'a description that an alias points at',
        'schema: 2\ndescription: &d x\nother: *d\n',
        /`description` key .* anchor or alias/,
      ],
      ['an alias whose anchor is missing', 'stages: *missing\n', /Unresolved alias/],
      ['an alias used before its anchor', 'a: *later\nb: &later x\n', /Unresolved alias/],
    ])('returns an error for %s', (_, content, error) => {
      const result = parseFactoryConfiguration(content);

      expect(result.error).toMatch(error);
      expect(result.stages).toEqual([]);
    });

    // Reading the file is how the editor finds out it cannot be read, so a file built to exhaust
    // the parser has to come back as a message rather than as a throw.
    it('returns an error for a file that expands without end', () => {
      const anchors = [
        ['b', 'a'],
        ['c', 'b'],
        ['d', 'c'],
        ['e', 'd'],
        ['f', 'e'],
        ['g', 'f'],
        ['h', 'g'],
      ];
      const content = anchors.reduce(
        (yaml, [name, prev]) =>
          `${yaml}${name}: &${name} [${`*${prev},`.repeat(9).slice(0, -1)}]\n`,
        'a: &a [x,x,x,x,x,x,x,x,x]\n',
      );

      expect(parseFactoryConfiguration(`${content}status:\n  build: *h\n`).error).toMatch(
        /Excessive alias count/,
      );
    });

    it('reads a file whose anchors are all outside the blocks the editor writes', () => {
      const content = 'schema: 2\ncustom: &d\n  a: 1\nalso: *d\nstatus:\n  build: In dev\n';

      expect(parseFactoryConfiguration(content).error).toBe(null);
    });

    it('reads the other keys of the status block without checking their type', () => {
      const content = [
        'schema: 2',
        'status:',
        '  triage: Start',
        '  build: In dev',
        '  complete: Done',
        '  by_work_item_type:',
        '    - issue: In dev',
        '      task: Start',
        '',
      ].join('\n');

      const { error, stages } = parseFactoryConfiguration(content);

      expect(error).toBe(null);
      expect(stages[0]).toMatchObject({ name: 'triage', status: 'Start' });
      expect(stages[2]).toMatchObject({ name: 'build', status: 'In dev' });
    });
  });

  describe('round trip', () => {
    it('keeps the file unchanged for an empty edit', () => {
      expect(updateStage(configuration, 'triage', {})).toBe(configuration);
    });

    it('changes only the edited line', () => {
      const result = updateStage(configuration, 'plan', { status: 'Breakdown' });

      expect(changedLines(configuration, result)).toEqual([
        { before: '  plan: Planning breakdown', after: '  plan: Breakdown' },
      ]);
    });

    it('keeps comments, key order, metadata and unknown keys', () => {
      const content = `${configuration}custom:\n  key: value # keep me\n`;
      const result = updateStage(content, 'build', { flow: 999 });

      expect(result).toContain('# Read by the flows of the factory, and by Sync.');
      expect(result).toContain("      milestone: '^\\d+\\.\\d+$'\n");
      expect(result).toContain('custom:\n  key: value # keep me');
      expect(changedLines(content, result)).toEqual([
        { before: '    flow: 414', after: '    flow: 999' },
      ]);
    });

    it('keeps the other keys of the status block on a stage edit', () => {
      const content = [
        'schema: 2',
        'status:',
        '  build: In dev',
        '  complete: Done',
        '  by_work_item_type:',
        '    - issue: In dev',
        '      task: Start',
        '',
      ].join('\n');

      const result = updateStage(content, 'build', { status: 'In review' });

      expect(changedLines(content, result)).toEqual([
        { before: '  build: In dev', after: '  build: In review' },
      ]);
    });

    it.each([
      [
        'a comment on its own line',
        'schema: 2\n# top\nstatus:\n  # why build is here\n  build: In dev\n',
      ],
      ['an inline comment', 'schema: 2\nstatus:\n  build: In dev # note\n  ship: Done # other\n'],
    ])('keeps %s', (_, content) => {
      expect(updateStage(content, 'triage', {})).toBe(content);
    });

    it('leaves the indentation of the file alone', () => {
      const content = 'schema: 2\nstatus:\n    build: In dev\n    ship: Done\n';

      expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
        'schema: 2\nstatus:\n    build: Dev\n    ship: Done\n',
      );
    });

    it.each([
      ['a block scalar body', 'schema: 2\nnote: |\n        eight spaces\n'],
      ['an indented comment', 'schema: 2\nstatus:\n      # a note\n'],
    ])('takes the indent from the blocks, not from %s', (_, prefix) => {
      const content = `${prefix}stages:\n  build:\n    enabled: true\n`;

      expect(updateStage(content, 'build', { checkpoint: true })).toContain(
        'stages:\n  build:\n    enabled: true\n    checkpoint: true\n',
      );
    });

    it('keeps the comment on an empty block it fills', () => {
      const content = 'schema: 2\nstages: # filled in by the UI\nstatus:\n  build: In dev\n';

      expect(enableStage(content, 'build')).toBe(
        'schema: 2\nstages:\n  # filled in by the UI\n  build:\n    enabled: true\nstatus:\n  build: In dev\n',
      );
    });

    it('leaves the line endings of the file alone', () => {
      const content = 'schema: 2\r\nstatus:\r\n  build: In dev\r\n';

      expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
        'schema: 2\r\nstatus:\r\n  build: Dev\r\n',
      );
    });

    it('does not wrap a long line it did not edit', () => {
      const name = 'A factory name that runs past the eighty characters YAML wraps at by default';
      const content = `schema: 2\nname: ${name}\nstatus:\n  build: In dev\n`;

      expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
        `schema: 2\nname: ${name}\nstatus:\n  build: Dev\n`,
      );
    });

    // Whitespace the parser does not record, so no edit can put it back. All of it reaches lines
    // the edit did not touch, which is why it is pinned rather than left to be discovered.
    // Nothing structural moves: no content, comment text, key or ordering is lost.
    describe('whitespace it cannot keep', () => {
      it('collapses a run of blank lines to one', () => {
        const content = 'schema: 2\nname: x\n\n\nstatus:\n  build: In dev\n\n\ncustom:\n  key: v\n';

        expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
          'schema: 2\nname: x\n\nstatus:\n  build: Dev\n\ncustom:\n  key: v\n',
        );
      });

      it('collapses the padding that aligns an inline comment', () => {
        const content =
          'schema: 2\nstatus:\n  triage: Start      # aligned\n  build: In dev      # aligned\n';

        expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
          'schema: 2\nstatus:\n  triage: Start # aligned\n  build: Dev # aligned\n',
        );
      });

      it('pads a flow collection, keeping it inline', () => {
        const content = 'schema: 2\nstatus: {build: In dev, ship: Done}\nkeep: [a, b]\n';

        expect(updateStage(content, 'build', { status: 'Dev' })).toBe(
          'schema: 2\nstatus: { build: Dev, ship: Done }\nkeep: [ a, b ]\n',
        );
      });

      // The width the file is stringified at stops long lines wrapping, and for the same reason
      // joins one the author wrapped. A plain scalar folds its line break to a space either way.
      it('joins a plain scalar wrapped by hand', () => {
        const content =
          'schema: 2\nnote: a plain scalar\n  wrapped by hand\nstatus:\n  build: In dev\n';

        expect(updateStage(content, 'build', { status: 'Done' })).toBe(
          'schema: 2\nnote: a plain scalar wrapped by hand\nstatus:\n  build: Done\n',
        );
      });

      it('indents a sequence written in its parent column', () => {
        const content = 'schema: 2\nkeep:\n- a\n- b\nstatus:\n  build: In dev\n';

        expect(updateStage(content, 'build', { status: 'Done' })).toBe(
          'schema: 2\nkeep:\n  - a\n  - b\nstatus:\n  build: Done\n',
        );
      });

      // Every block scalar body is written at the indent of the file, so one indented differently
      // moves. Reading the indent from the blocks keeps this to the body itself.
      it('re-indents the body of a block scalar', () => {
        const content = 'schema: 2\nnote: |\n    four spaces\nstatus:\n  build: In dev\n';

        expect(updateStage(content, 'build', { status: 'Done' })).toBe(
          'schema: 2\nnote: |\n  four spaces\nstatus:\n  build: Done\n',
        );
      });
    });

    it('writes into an empty status block without reflowing it', () => {
      expect(updateStage('schema: 2\n# keep me\nstatus:\n', 'plan', { status: 'Planning' })).toBe(
        'schema: 2\n# keep me\nstatus:\n  plan: Planning\n',
      );
    });

    it('writes into a status block emptied by clearing every status', () => {
      const emptied = updateStage('schema: 2\nstatus:\n  plan: Planning\n', 'plan', { status: '' });

      expect(updateStage(emptied, 'build', { status: 'In dev' })).toBe(
        'schema: 2\nstatus:\n  build: In dev\n',
      );
    });
  });

  describe('updateStage', () => {
    it('removes keys set to null', () => {
      const content =
        'schema: 2\nstages:\n  build:\n    enabled: true\n    mark_merge_requests_ready: true\n';
      const result = updateStage(content, 'build', { mark_merge_requests_ready: null });

      expect(result).toBe('schema: 2\nstages:\n  build:\n    enabled: true\n');
    });

    it('writes settings for a stage that had none', () => {
      const result = updateStage(configuration, 'ship', { manual: true });

      expect(result).toContain('  ship:\n    manual: true\n');
      expect(stageOf(result, 'ship').manual).toBe(true);
    });

    it('removes the settings block of a stage that has none left', () => {
      const result = updateStage('schema: 2\nstages:\n  plan:\n    enabled: true\n', 'plan', {
        enabled: null,
      });

      expect(result).toBe('schema: 2\n');
    });

    it('removes a cleared status', () => {
      const result = updateStage(configuration, 'build', { status: '' });

      expect(result).not.toContain('build: In dev');
      expect(stageOf(result, 'build')).toMatchObject({ enabled: true, status: '' });
    });

    it('clears a setting the stage never had', () => {
      expect(updateStage('schema: 2\nstatus:\n  ship: Done\n', 'ship', { flow: null })).toBe(
        'schema: 2\nstatus:\n  ship: Done\n',
      );
    });

    it('writes a checkpoint under the stage', () => {
      const result = updateStage(configuration, 'build', { checkpoint: true });

      expect(stageOf(result, 'build')).toMatchObject({ checkpoint: true });
    });

    it('writes metadata under the stage', () => {
      const result = updateStage(configuration, 'plan', { metadata: { key: 'value' } });

      expect(result).toContain('  plan:\n    enabled: true\n    metadata:\n      key: value\n');
    });

    it('throws for content it cannot read', () => {
      expect(() => updateStage('stages: [', 'triage', { status: 'x' })).toThrow();
    });

    it('throws rather than writing schema 2 keys into an M1 file', () => {
      const content =
        'factory: x\nstatus:\n  build: In dev\nstages:\n  build:\n    start: automated\n';

      expect(() => enableStage(content, 'build')).toThrow(/not a `schema: 2` file/);
    });

    it.each`
      description               | content                   | expected
      ${'no content at all'}    | ${''}                     | ${'schema: 2\nstatus:\n  triage: Start\nstages:\n  triage:\n    enabled: true\n'}
      ${'nothing but comments'} | ${'# nothing here yet\n'} | ${'# nothing here yet\n\nschema: 2\nstatus:\n  triage: Start\nstages:\n  triage:\n    enabled: true\n'}
      ${'an empty mapping'}     | ${'{}\n'}                 | ${'schema: 2\nstatus:\n  triage: Start\nstages:\n  triage:\n    enabled: true\n'}
    `('writes schema 2 first into a file with $description', ({ content, expected }) => {
      const result = enableStage(content, 'triage', { status: 'Start' });

      expect(result).toBe(expected);
      expect(parseFactoryConfiguration(result).error).toBe(null);
    });

    it('makes a stage manual, dropping the settings only a flow uses', () => {
      const content =
        'schema: 2\nstages:\n  triage:\n    enabled: true\n    flow: 412\n    checkpoint: true\n    metadata:\n      marker_label: sf\n';
      const result = updateStage(content, 'triage', {
        manual: true,
        flow: null,
        checkpoint: null,
        mark_merge_requests_ready: null,
        metadata: null,
      });

      expect(result).toBe('schema: 2\nstages:\n  triage:\n    enabled: true\n    manual: true\n');
    });

    it('gives Review back its implicit checkpoint as the checkpoint is cleared', () => {
      const content = 'schema: 2\nstages:\n  review:\n    enabled: true\n    checkpoint: false\n';
      const result = updateStage(content, 'review', { checkpoint: null });

      expect(result).toBe('schema: 2\nstages:\n  review:\n    enabled: true\n');
      expect(stageOf(result, 'review').checkpoint).toBe(true);
    });
  });

  describe('enableStage', () => {
    it('writes enabled first in the block of a stage it turns on', () => {
      expect(
        enableStage('schema: 2\n', 'build', { mark_merge_requests_ready: true, flow: 414 }),
      ).toBe(
        'schema: 2\nstages:\n  build:\n    enabled: true\n    mark_merge_requests_ready: true\n    flow: 414\n',
      );
    });

    it('writes into a template without reflowing it', () => {
      expect(enableStage(buildTemplate('group/project'), 'triage', { status: 'Start' })).toBe(
        'schema: 2\nname: group/project\nstatus:\n  triage: Start\nstages:\n  triage:\n    enabled: true\n',
      );
    });

    it('enables a stage, with its status and settings', () => {
      const result = enableStage(configuration, 'ship', { status: 'Done', manual: true });

      expect(stageOf(result, 'ship')).toMatchObject({
        enabled: true,
        manual: true,
        status: 'Done',
      });
    });

    it('adds the status block to a file without one', () => {
      expect(enableStage('schema: 2\nname: x\n', 'triage', { status: 'Start' })).toBe(
        'schema: 2\nname: x\nstatus:\n  triage: Start\nstages:\n  triage:\n    enabled: true\n',
      );
    });
  });

  describe('disableStage', () => {
    it('removes the settings of a stage it turns off, and keeps its status', () => {
      const result = disableStage(configuration, 'verify');

      expect(stageOf(result, 'verify')).toMatchObject({
        enabled: false,
        manual: false,
        status: 'Verifying',
      });
      expect(result).not.toContain('  verify:\n    enabled');
    });

    it('removes the stages block with the last stage that has settings', () => {
      expect(
        disableStage(
          'schema: 2\nstatus:\n  plan: P\nstages:\n  plan:\n    enabled: true\n',
          'plan',
        ),
      ).toBe('schema: 2\nstatus:\n  plan: P\n');
    });

    it('turns off a stage in a file with no stages block', () => {
      expect(disableStage('schema: 2\nstatus:\n  plan: P\n', 'plan')).toBe(
        'schema: 2\nstatus:\n  plan: P\n',
      );
    });
  });

  describe('updatePlanApprovedStatus', () => {
    it('sets and removes the plan_approved status', () => {
      const removed = updatePlanApprovedStatus(configuration, '');

      expect(removed).not.toContain('plan_approved');
      expect(
        parseFactoryConfiguration(updatePlanApprovedStatus(removed, 'Approved')).planApprovedStatus,
      ).toBe('Approved');
    });

    it('changes only the plan_approved line', () => {
      expect(
        changedLines(configuration, updatePlanApprovedStatus(configuration, 'Approved')),
      ).toEqual([
        { before: '  plan_approved: Ready for development', after: '  plan_approved: Approved' },
      ]);
    });
  });

  describe('updateReview', () => {
    it('writes the review settings under stages.review, not a top-level review key', () => {
      const result = updateReview(configuration, { reviewer: 'someone', max_fix_runs: 5 });

      expect(parseFactoryConfiguration(result).review).toEqual({
        reviewer: 'someone',
        maxFixRuns: 5,
      });
      expect(result).not.toMatch(/^review:/m);
    });

    it('removes blank values', () => {
      expect(updateReview(configuration, { max_fix_runs: '' })).not.toContain('max_fix_runs:');
    });

    it('removes the review block with its last setting', () => {
      expect(
        updateReview('schema: 2\nstages:\n  review:\n    max_fix_runs: 3\n', {
          max_fix_runs: null,
        }),
      ).toBe('schema: 2\n');
    });
  });

  describe('updateFactoryDetails', () => {
    it('writes the name, description and visibility in place', () => {
      const result = updateFactoryDetails(configuration, {
        name: 'Renamed',
        description: 'Another description',
        visibility: 'private',
      });

      expect(changedLines(configuration, result)).toEqual([
        { before: 'name: My factory', after: 'name: Renamed' },
        {
          before: "description: The factory for our product's projects",
          after: 'description: Another description',
        },
        { before: 'visibility: restricted', after: 'visibility: private' },
      ]);
    });

    it('removes a blank description', () => {
      expect(updateFactoryDetails(configuration, { description: '' })).not.toContain(
        'description:',
      );
    });

    it('ignores keys other than the factory details', () => {
      expect(updateFactoryDetails(configuration, { schema: 3, status: null })).toBe(configuration);
    });
  });

  describe('buildTemplate', () => {
    it('starts a schema 2 file with no stage enabled', () => {
      const template = buildTemplate('My factory');
      const { error, schema, name, stages } = parseFactoryConfiguration(template);

      expect(template).toBe('schema: 2\nname: My factory\n');
      expect({ error, schema, name }).toEqual({ error: null, schema: 2, name: 'My factory' });
      expect(stages).toHaveLength(6);
      expect(stages.every(({ enabled }) => !enabled)).toBe(true);
    });

    // Written through the same stringify as every edit, so a name past the width YAML wraps at
    // is not folded here and then unfolded by the first edit.
    it('does not wrap a long name', () => {
      const name =
        'The Software Factory for the Payments Platform and all of its consumer services';
      const template = buildTemplate(name);

      expect(template).toBe(`schema: 2\nname: ${name}\n`);
      expect(enableStage(template, 'triage', { status: 'Start' })).toContain(`name: ${name}\n`);
    });
  });

  describe('findDefaultFlowId', () => {
    const flows = [
      { id: 1, name: 'Custom', foundationalFlowReference: null },
      { id: 2, name: 'Developer', foundationalFlowReference: 'developer/v1' },
      { id: 3, name: 'Generate Workplan', foundationalFlowReference: 'workplan/v1' },
    ];

    it.each`
      stage       | expected
      ${'plan'}   | ${3}
      ${'build'}  | ${2}
      ${'review'} | ${2}
      ${'triage'} | ${null}
      ${'ship'}   | ${null}
    `('returns $expected for $stage', ({ stage, expected }) => {
      expect(findDefaultFlowId(flows, stage)).toBe(expected);
    });

    it('returns null for a default flow the project has not enabled', () => {
      expect(findDefaultFlowId([flows[0]], 'build')).toBe(null);
    });
  });

  describe('runsFlow', () => {
    it.each`
      name        | enabled  | manual   | runs
      ${'build'}  | ${true}  | ${false} | ${true}
      ${'build'}  | ${true}  | ${true}  | ${false}
      ${'build'}  | ${false} | ${false} | ${false}
      ${'review'} | ${true}  | ${false} | ${true}
      ${'review'} | ${true}  | ${true}  | ${false}
    `('for $name, enabled $enabled, manual $manual: $runs', ({ runs, ...stage }) => {
      expect(runsFlow(stage)).toBe(runs);
    });
  });

  describe('findNextEnabledStage', () => {
    const { stages } = parseFactoryConfiguration(configuration);

    it('skips stages that are not enabled, and stops at a manual one', () => {
      expect(findNextEnabledStage(stages, 'build').name).toBe('verify');
    });

    it('returns null with no enabled stage after it', () => {
      expect(findNextEnabledStage(stages, 'review')).toBe(null);
    });

    it('returns null for a stage that is not in the list', () => {
      expect(findNextEnabledStage(stages, 'nope')).toBe(null);
    });
  });

  describe('findUnusedStatus', () => {
    const { stages } = parseFactoryConfiguration(configuration);
    const statusNames = ['start', 'In dev', 'Verifying', 'Done'];

    it('returns the first status no enabled stage uses, ignoring case', () => {
      expect(findUnusedStatus(stages, ['start', 'IN DEV', 'Done'], 'ship')).toBe('Done');
    });

    it('does not offer the status of a manual stage', () => {
      expect(findUnusedStatus(stages, statusNames.slice(1), 'ship')).toBe('Done');
    });

    it('offers the status of a stage that is not enabled', () => {
      const disabled = disableStage(configuration, 'verify');

      expect(
        findUnusedStatus(parseFactoryConfiguration(disabled).stages, ['Verifying'], 'ship'),
      ).toBe('Verifying');
    });

    it('counts the stage being enabled as free to reuse its own status', () => {
      expect(findUnusedStatus(stages, statusNames, 'triage')).toBe('start');
    });

    it('returns an empty string with every status used', () => {
      expect(findUnusedStatus(stages, ['Start', 'In dev'], 'ship')).toBe('');
    });
  });
});
