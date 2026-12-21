import * as utils from '~/diffs/components/diff_row_utils';
import { getDiffFileMock } from 'jest/diffs/mock_data/diff_file';
import setWindowLocation from 'helpers/set_window_location_helper';

describe('diff_row_utils', () => {
  describe('createFileUrl', () => {
    it(`should return linked file URL`, () => {
      const diffFile = getDiffFileMock();
      const url = utils.createFileUrl(diffFile);
      expect(url.searchParams.get('file')).toBe(diffFile.file_hash);
      expect(url.hash).toBe(`#diff-content-${diffFile.file_hash}`);
    });

    it(`removes existing linked file search param`, () => {
      const newLocation = new URL(window.location);
      newLocation.searchParams.append('file', 'foo');
      setWindowLocation(newLocation.toString());
      const diffFile = getDiffFileMock();
      const url = utils.createFileUrl(diffFile);
      expect(url.searchParams.get('file')).toBe(diffFile.file_hash);
      expect(url.hash).toBe(`#diff-content-${diffFile.file_hash}`);
    });
  });
});
