import { visitUrl, webIDEUrl } from '~/lib/utils/url_utility';
import { openWebIDE } from '~/lib/utils/web_ide_navigator';

jest.mock('~/lib/utils/url_utility', () => ({
  visitUrl: jest.fn(),
  webIDEUrl: jest.fn().mockImplementation((path) => `/-/ide/projects${path}`),
}));

describe('openWebIDE', () => {
  it('throws a TypeError and does not call visitUrl without a projectPath', () => {
    expect(() => {
      openWebIDE();
    }).toThrow(new TypeError('projectPath parameter is required'));
    expect(visitUrl).not.toHaveBeenCalled();
  });

  describe('when called with a projectPath and without a fileName', () => {
    const params = { projectPath: 'project-path' };

    beforeEach(() => {
      openWebIDE(params.projectPath);
    });

    it('calls visitUrl with the Web IDE path', () => {
      const expectedNonIDEPath = `/${params.projectPath}/edit/main/-/`;
      const expectedIDEPath = `/-/ide/projects${expectedNonIDEPath}`;

      expect(webIDEUrl).toHaveBeenCalledWith(expectedNonIDEPath);
      expect(visitUrl).toHaveBeenCalledWith(expectedIDEPath);
    });
  });

  describe('when called with a projectPath and a fileName', () => {
    const params = { projectPath: 'project-path', fileName: 'README' };

    beforeEach(() => {
      openWebIDE(params.projectPath, params.fileName);
    });

    it('calls visitUrl with the Web IDE path', () => {
      const expectedNonIDEPath = `/${params.projectPath}/edit/main/-/${params.fileName}/`;
      const expectedIDEPath = `/-/ide/projects${expectedNonIDEPath}`;

      expect(webIDEUrl).toHaveBeenCalledWith(expectedNonIDEPath);
      expect(visitUrl).toHaveBeenCalledWith(expectedIDEPath);
    });
  });
});
