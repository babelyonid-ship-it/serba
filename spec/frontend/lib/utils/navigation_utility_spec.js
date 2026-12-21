import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import {
  findAndFollowLink,
  findAndFollowChildLink,
  initPrefetchLinks,
  prefetchDocument,
  registerNavShortcutLinks,
} from '~/lib/utils/navigation_utility';
import { visitUrl } from '~/lib/utils/url_utility';

jest.mock('~/lib/utils/url_utility');

describe('findAndFollowLink', () => {
  describe('when the selector exists', () => {
    const href = '/some/path';

    beforeEach(() => {
      setHTMLFixture(`<a class="my-shortcut" href="${href}">link</a>`);

      findAndFollowLink('.my-shortcut');
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('visits the link', () => {
      expect(visitUrl).toHaveBeenCalledWith(href);
    });
  });

  describe('when the selector does not exist', () => {
    beforeEach(() => {
      findAndFollowLink('.this-selector-does-not-exist');
    });

    it('does not visit a URL', () => {
      expect(visitUrl).not.toHaveBeenCalled();
    });
  });
});

describe('registerNavShortcutLinks', () => {
  const menuItems = [
    {
      title: 'Code',
      link: '/flightjs/Flight/-/tree/master',
      link_classes: 'shortcuts-tree',
      items: [
        {
          title: 'Commits',
          link: '/flightjs/Flight/-/commits/master',
          link_classes: 'shortcuts-commits',
        },
        { title: 'Branches', link: '/flightjs/Flight/-/branches' },
      ],
    },
    { title: 'No link', link_classes: 'shortcuts-no-link' },
  ];

  beforeEach(() => {
    registerNavShortcutLinks(menuItems);
  });

  afterEach(() => {
    registerNavShortcutLinks([]);
    resetHTMLFixture();
  });

  it('follows a registered link that is not rendered in the DOM', () => {
    findAndFollowLink('.shortcuts-tree');

    expect(visitUrl).toHaveBeenCalledWith('/flightjs/Flight/-/tree/master');
  });

  it('registers links of nested menu items', () => {
    findAndFollowLink('.shortcuts-commits');

    expect(visitUrl).toHaveBeenCalledWith('/flightjs/Flight/-/commits/master');
  });

  it('prefers a link rendered in the DOM over a registered one', () => {
    setHTMLFixture(`<a class="shortcuts-tree" href="/dom/path">link</a>`);

    findAndFollowLink('.shortcuts-tree');

    expect(visitUrl).toHaveBeenCalledWith('/dom/path');
  });

  it('ignores items without a link', () => {
    findAndFollowLink('.shortcuts-no-link');

    expect(visitUrl).not.toHaveBeenCalled();
  });

  it('does not visit a URL for selectors that match neither the DOM nor registered links', () => {
    findAndFollowLink('.js-wiki-edit');

    expect(visitUrl).not.toHaveBeenCalled();
  });

  it('does not follow registered links after they are re-registered with new items', () => {
    registerNavShortcutLinks([]);

    findAndFollowLink('.shortcuts-tree');

    expect(visitUrl).not.toHaveBeenCalled();
  });

  it('follows a registered link that is not rendered in the DOM via findAndFollowChildLink', () => {
    findAndFollowChildLink('.shortcuts-tree');

    expect(visitUrl).toHaveBeenCalledWith('/flightjs/Flight/-/tree/master');
  });
});

describe('findAndFollowChildLink', () => {
  describe('when the selector exists', () => {
    const href = '/some/path';

    beforeEach(() => {
      setHTMLFixture(`<li class="gl-disclosure-item my-shortcut"><a href="${href}">link</a></li>`);

      findAndFollowChildLink('.my-shortcut');
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('visits the child link', () => {
      expect(visitUrl).toHaveBeenCalledWith(href);
    });
  });

  describe('when the parent is a link', () => {
    const parentHref = '/some/path';

    beforeEach(() => {
      setHTMLFixture(`<a class="my-shortcut" href="${parentHref}"><span>link</span></a>`);

      findAndFollowChildLink('.my-shortcut');
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('defaults to findAndFollowLink', () => {
      expect(visitUrl).toHaveBeenCalledWith(parentHref);
    });
  });

  describe('when the parent and a child are both links', () => {
    const parentHref = '/parent/path';
    const childHref = '/child/path';

    beforeEach(() => {
      setHTMLFixture(
        `<a class="my-shortcut" href="${parentHref}"><a href="${childHref}">link</a></a>`,
      );

      findAndFollowChildLink('.my-shortcut');
    });

    it('prioritizes the parent link over the child link', () => {
      expect(visitUrl).toHaveBeenCalledWith('/parent/path');
      expect(visitUrl).toHaveBeenCalledTimes(1);
    });
  });

  describe('when the selector does not exist', () => {
    beforeEach(() => {
      findAndFollowChildLink('.this-selector-does-not-exist');
    });

    it('does not visit a URL', () => {
      expect(visitUrl).not.toHaveBeenCalled();
    });
  });
});

describe('prefetchDocument', () => {
  it('creates a prefetch link tag', () => {
    const linkElement = document.createElement('link');

    jest.spyOn(document, 'createElement').mockImplementation(() => linkElement);
    jest.spyOn(document.head, 'appendChild');

    prefetchDocument('index.htm');

    expect(document.head.appendChild).toHaveBeenCalledWith(linkElement);
    expect(linkElement.href).toEqual('http://test.host/index.htm');
    expect(linkElement.rel).toEqual('prefetch');
    expect(linkElement.getAttribute('as')).toEqual('document');
  });
});

describe('initPrefetchLinks', () => {
  let newLink;

  beforeEach(() => {
    newLink = document.createElement('a');
    newLink.href = 'index_prefetch.htm';
    newLink.classList.add('js-test-prefetch-link');
    document.body.appendChild(newLink);
  });

  describe('when a link is hovered', () => {
    beforeEach(() => {
      const mouseOverEvent = new Event('mouseover');

      jest.spyOn(newLink, 'addEventListener');

      initPrefetchLinks('.js-test-prefetch-link');
      newLink.dispatchEvent(mouseOverEvent);
    });

    it('adds mouse out handlers to all links', () => {
      expect(newLink.addEventListener).toHaveBeenCalled();
    });
  });

  describe('when a link is hovered for less than 100ms', () => {
    beforeEach(() => {
      const mouseOverEvent = new Event('mouseover');
      const mouseOutEvent = new Event('mouseout');

      jest.spyOn(newLink, 'addEventListener');
      jest.spyOn(document.head, 'appendChild');

      initPrefetchLinks('.js-test-prefetch-link');
      newLink.dispatchEvent(mouseOverEvent);
      newLink.dispatchEvent(mouseOutEvent);

      jest.runAllTimers();
    });

    it('does not prefetch the document', () => {
      expect(document.head.appendChild).not.toHaveBeenCalled();
    });
  });

  describe('executes correctly when hovering long enough', () => {
    const mouseOverEvent = new Event('mouseover');

    beforeEach(() => {
      jest.spyOn(global, 'setTimeout');
      jest.spyOn(newLink, 'removeEventListener');
    });

    it('calls prefetchDocument which adds to document', () => {
      jest.spyOn(document.head, 'appendChild');

      initPrefetchLinks('.js-test-prefetch-link');
      newLink.dispatchEvent(mouseOverEvent);

      jest.runAllTimers();

      expect(setTimeout).toHaveBeenCalledWith(expect.any(Function), 100);
      expect(document.head.appendChild).toHaveBeenCalled();
    });

    it('removes the mouseover listener after it fires so the prefetch runs once', () => {
      initPrefetchLinks('.js-test-prefetch-link');
      newLink.dispatchEvent(mouseOverEvent);

      jest.runAllTimers();

      expect(newLink.removeEventListener).toHaveBeenCalledWith(
        'mouseover',
        expect.any(Function),
        true,
      );
    });
  });
});
