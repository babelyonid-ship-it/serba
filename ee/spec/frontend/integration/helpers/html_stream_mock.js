import { ChunkWriter } from '~/streaming/chunk_writer';

// jsdom's `document.write` reparses the whole document on each call instead of appending,
// so the real HtmlStream renders nothing. This one collects what ChunkWriter writes and
// parses it into the same `<streaming-element>` when the stream ends.
export class HtmlStream {
  chunks = [];

  closed = false;

  constructor(element) {
    this.streamingElement = element.appendChild(document.createElement('streaming-element'));
  }

  withChunkWriter(config) {
    return new ChunkWriter(this, config);
  }

  write(chunk) {
    if (!this.closed) this.chunks.push(chunk);
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    this.streamingElement.innerHTML = this.chunks.join('');
  }

  // A browser has already parsed every written chunk by the time a stream aborts; ChunkWriter
  // drops its unwritten buffer first. So an abort leaves exactly the written chunks.
  abort() {
    this.close();
  }
}
