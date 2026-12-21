import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { run } from 'scripts/frontend/check_vue_shared_allowlist.mjs';

const CE_FILE = 'app/assets/javascripts/vue_shared/components/shared.vue';
const EE_FILE = 'ee/app/assets/javascripts/vue_shared/components/shared_ee.vue';
const GONE_FILE = 'app/assets/javascripts/vue_shared/components/gone.vue';
const TYPO_ENTRY = 'app/assets/javascripts/vue_sharedx/components/shared.vue';
const ALLOWLIST = 'config/vue_shared_allowlist.txt';

describe('check_vue_shared_allowlist', () => {
  let root;
  let exitCode;
  let errorSpy;

  const writeFile = (file, contents = '') => {
    mkdirSync(dirname(join(root, file)), { recursive: true });
    writeFileSync(join(root, file), contents);
  };
  const writeAllowlist = (entries) => writeFile(ALLOWLIST, `# header\n${entries.join('\n')}\n`);
  const readAllowlist = () => readFileSync(join(root, ALLOWLIST), 'utf8');

  beforeEach(() => {
    root = mkdtempSync(join(tmpdir(), 'vue-shared-allowlist-'));
    execFileSync('git', ['init', '-q'], { cwd: root });
    jest.spyOn(console, 'log').mockImplementation(() => {});
    errorSpy = jest.spyOn(console, 'error').mockImplementation(() => {});

    writeFile(CE_FILE);
    writeFile(EE_FILE);
    execFileSync('git', ['add', CE_FILE, EE_FILE], { cwd: root });
  });

  afterEach(() => {
    rmSync(root, { recursive: true, force: true });
  });

  describe('when every file is on the allowlist', () => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, EE_FILE]);
      exitCode = run({ root });
    });

    it('passes', () => {
      expect(exitCode).toBe(0);
      expect(errorSpy).not.toHaveBeenCalled();
    });
  });

  describe('when a file git ignores is not on the allowlist', () => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, EE_FILE]);
      writeFile('.gitignore', '.DS_Store\n');
      writeFile('app/assets/javascripts/vue_shared/.DS_Store');
      exitCode = run({ root });
    });

    it('passes', () => {
      expect(exitCode).toBe(0);
    });
  });

  describe('when a story file is not on the allowlist', () => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, EE_FILE]);
      writeFile('app/assets/javascripts/vue_shared/components/shared.stories.js');
      exitCode = run({ root });
    });

    it('passes', () => {
      expect(exitCode).toBe(0);
    });
  });

  describe.each([
    ['CE', 'app/assets/javascripts/vue_shared/components/new.vue'],
    ['EE', 'ee/app/assets/javascripts/vue_shared/components/new.vue'],
    ['dot', 'app/assets/javascripts/vue_shared/.helpers/new.js'],
  ])('when a %s file is not on the allowlist', (_, newFile) => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, EE_FILE]);
      writeFile(newFile);
      exitCode = run({ root });
    });

    it('fails and names the file and the exception process', () => {
      expect(exitCode).toBe(1);
      expect(errorSpy).toHaveBeenCalledWith(expect.stringContaining(`  ${newFile}`));
      expect(errorSpy).toHaveBeenCalledWith(expect.stringContaining('#g-ui_platform'));
    });
  });

  describe('when allowlist entries do not match a file', () => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, GONE_FILE, TYPO_ENTRY, EE_FILE]);
    });

    describe('without --fix', () => {
      beforeEach(() => {
        exitCode = run({ root });
      });

      it('fails and names the entries', () => {
        expect(exitCode).toBe(1);
        expect(errorSpy).toHaveBeenCalledWith(expect.stringContaining(`  ${GONE_FILE}`));
        expect(errorSpy).toHaveBeenCalledWith(expect.stringContaining(`  ${TYPO_ENTRY}`));
      });
    });

    describe('with --fix', () => {
      beforeEach(() => {
        exitCode = run({ root, fix: true });
      });

      it('removes the entries and keeps the others', () => {
        expect(exitCode).toBe(0);
        expect(readAllowlist()).toBe(`# header\n${CE_FILE}\n${EE_FILE}\n`);
      });
    });
  });

  describe('when a tracked file is deleted on disk', () => {
    beforeEach(() => {
      writeAllowlist([CE_FILE, EE_FILE]);
      rmSync(join(root, CE_FILE));
      exitCode = run({ root });
    });

    it('fails and names the entry', () => {
      expect(exitCode).toBe(1);
      expect(errorSpy).toHaveBeenCalledWith(expect.stringContaining(`  ${CE_FILE}`));
    });
  });
});
