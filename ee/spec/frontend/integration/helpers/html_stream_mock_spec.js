import { http, HttpResponse } from 'msw';
import { toPolyfillReadable } from '~/streaming/polyfills';
import { renderHtmlStreams } from '~/streaming/render_html_streams';
import { HtmlStream } from '~/streaming/html_stream';
import { server } from '../server';

describe('HTML streaming in the integration harness', () => {
  const html = '<p data-testid="first">First</p><p data-testid="second">Second</p>';
  let element;

  beforeEach(() => {
    server.use(
      http.get(
        '/stream',
        () => new HttpResponse(html, { headers: { 'Content-Type': 'text/html' } }),
      ),
    );
    element = document.createElement('div');
  });

  it('renders a fetched HTML stream into the element', async () => {
    const response = await fetch('/stream');

    await renderHtmlStreams([toPolyfillReadable(response.body)], element);

    expect(element.querySelector('streaming-element').innerHTML).toBe(html);
  });

  describe('when the stream aborts', () => {
    beforeEach(() => {
      const stream = new HtmlStream(element);

      stream.write('<p>First</p>');
      stream.abort();
    });

    it('keeps the written chunks', () => {
      expect(element.querySelector('streaming-element').innerHTML).toBe('<p>First</p>');
    });
  });

  it('renders once and ignores writes after the stream ends', () => {
    const stream = new HtmlStream(element);
    stream.write('<p>First</p>');
    stream.abort();
    const rendered = element.querySelector('streaming-element').firstChild;

    stream.write('<p>Late</p>');
    stream.abort();
    stream.close();

    expect(element.querySelector('streaming-element').innerHTML).toBe('<p>First</p>');
    expect(element.querySelector('streaming-element').firstChild).toBe(rendered);
  });
});
