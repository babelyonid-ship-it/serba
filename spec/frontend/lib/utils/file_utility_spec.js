import { readFileAsDataURL } from '~/lib/utils/file_utility';

describe('File utilities', () => {
  describe('readFileAsDataURL', () => {
    it('reads a file and returns its output as a data url', () => {
      const file = new File(['foo'], 'foo.png', { type: 'image/png' });

      return readFileAsDataURL(file).then((contents) => {
        expect(contents).toBe('data:image/png;base64,Zm9v');
      });
    });

    describe('when the file cannot be read', () => {
      const error = new Error('unreadable');

      beforeEach(() => {
        jest.spyOn(FileReader.prototype, 'readAsDataURL').mockImplementation(function mockRead() {
          Object.defineProperty(this, 'error', { value: error, configurable: true });
          this.dispatchEvent(new Event('error'));
        });
      });

      it('rejects instead of staying pending', async () => {
        await expect(readFileAsDataURL(new File([''], 'foo.png'))).rejects.toBe(error);
      });
    });
  });
});
