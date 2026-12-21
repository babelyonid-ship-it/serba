import { findDiffFiles, mountMergeRequestRapidDiffsApp } from './test_setup';

describe('Rapid Diffs integration setup', () => {
  let firstApp;
  let app;

  describe('when the elements are already defined', () => {
    setupBeforeEach(async () => {
      firstApp = await mountMergeRequestRapidDiffsApp();
      app = await mountMergeRequestRapidDiffsApp();
    });

    it('mounts every file into the latest app', () => {
      expect(app).not.toBe(firstApp);
      expect(findDiffFiles().every((file) => file.app === app)).toBe(true);
    });
  });
});
