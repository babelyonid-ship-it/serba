# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Banzai::Filter::SanitizationFilter, feature_category: :markdown do
  include FilterSpecHelper
  using RSpec::Parameterized::TableSyntax

  it_behaves_like 'default allowlist'

  describe 'custom allowlist' do
    it 'customizes the allowlist only once' do
      instance = described_class.new('Foo')
      control_count = instance.allowlist[:transformers].size

      3.times { instance.allowlist }

      expect(instance.allowlist[:transformers].size).to eq control_count
    end

    it 'customizes the allowlist only once for different instances' do
      instance1 = described_class.new('Foo1')
      instance2 = described_class.new('Foo2')
      control_count = instance1.allowlist[:transformers].size

      instance1.allowlist
      instance2.allowlist

      expect(instance1.allowlist[:transformers].size).to eq control_count
      expect(instance2.allowlist[:transformers].size).to eq control_count
    end

    it 'sanitizes `class` attribute from all elements' do
      act = %q(<pre class="code highlight white c"><code>&lt;span class="k"&gt;def&lt;/span&gt;</code></pre>)
      exp = %q(<pre><code>&lt;span class="k"&gt;def&lt;/span&gt;</code></pre>)
      expect(filter(act).to_html).to eq exp
    end

    it 'sanitizes `class` attribute from non-highlight spans' do
      act = %q(<span class="k">def</span>)
      expect(filter(act).to_html).to eq %q(<span>def</span>)
    end

    it 'allows `text-align` property in `style` attribute on table elements' do
      html = <<~HTML
        <table>
          <tr><th style="text-align: center">Head</th></tr>
          <tr><td style="text-align: right">Body</th></tr>
        </table>
      HTML

      doc = filter(html)

      expect(doc.at_css('th')['style']).to eq 'text-align: center'
      expect(doc.at_css('td')['style']).to eq 'text-align: right'
    end

    it 'disallows other properties in `style` attribute on table elements' do
      html = <<~HTML
        <table>
          <tr><th style="text-align: foo">Head</th></tr>
          <tr><td style="position: fixed; height: 50px; width: 50px; background: red; z-index: 999; font-size: 36px; text-align: center">Body</th></tr>
        </table>
      HTML

      doc = filter(html)

      expect(doc.at_css('th')['style']).to be_nil
      expect(doc.at_css('td')['style']).to eq 'text-align: center'
    end

    it 'disallows `text-align` property in `style` attribute on other elements' do
      html = <<~HTML
        <div style="text-align: center">Text</div>
      HTML

      doc = filter(html)

      expect(doc.at_css('div')['style']).to be_nil
    end

    describe 'table column widths' do
      it 'allows `ch` `width` in `style` attribute on `col` elements' do
        html = <<~HTML
          <table>
            <colgroup><col style="width:30ch"><col style="width: 4ch;"></colgroup>
            <tr><td>a</td><td>b</td></tr>
          </table>
        HTML

        doc = filter(html)

        expect(doc.css('table > colgroup > col').pluck('style')).to eq(['width: 30ch', 'width: 4ch'])
      end

      it 'allows `col` elements without a `style` attribute' do
        html = <<~HTML
          <table>
            <colgroup><col><col></colgroup>
            <tr><td>a</td><td>b</td></tr>
          </table>
        HTML

        doc = filter(html)

        expect(doc.css('table > colgroup > col').map { |col| col.key?('style') }).to eq([false, false])
      end

      where(:style) do
        [
          'width: 30px',
          'width: 30%',
          'width: 1.5ch',
          'width: 10000ch',
          'width: 30ch; color: red',
          'color: red; width: 30ch',
          'width: calc(30ch)',
          'text-align: center'
        ]
      end

      with_them do
        it 'disallows other `style` values on `col` elements' do
          input = Nokogiri::HTML5.fragment('<table><colgroup><col></colgroup><tr><td>a</td></tr></table>')
          input.at_css('col')['style'] = style

          doc = filter(input)

          expect(doc.at_css('col')).to be_present
          expect(doc.at_css('col')['style']).to be_nil
        end
      end

      it 'disallows `width` property in `style` attribute on table cells' do
        html = <<~HTML
          <table>
            <tr><th style="width: 30ch">Head</th></tr>
            <tr><td style="width: 30ch">Body</td></tr>
          </table>
        HTML

        doc = filter(html)

        expect(doc.at_css('th')['style']).to be_nil
        expect(doc.at_css('td')['style']).to be_nil
      end
    end

    describe 'image and figure dimensions and styling', :aggregate_failures do
      it 'strips dimension styles by default when allow_image_dimensions is not enabled' do
        html = <<~HTML
          <img src="example.jpg" style="width: 50%; height: 9999px;">
          <figure style="width: 50%;"></figure>
          <div class="figure" style="height: 9999em;"></div>
        HTML
        doc = filter(html)

        expect(doc.at_css('img')['style']).to be_nil
        expect(doc.at_css('figure')['style']).to be_nil
        expect(doc.at_css('div')['style']).to be_nil
        expect(doc.at_css('div')['class']).to be_nil
      end

      context 'when allow_image_dimensions is enabled' do
        let(:context) { { allow_image_dimensions: true } }

        it 'allows width and height styles on img without setting html dimension attributes' do
          html = '<img src="example.jpg" style="width: 50%; height: 200px;">'
          doc = filter(html, context)
          img = doc.at_css('img')

          expect(img['style']).to eq 'width: 50%; height: 200px'
          expect(img['width']).to be_nil
          expect(img['height']).to be_nil
        end

        it 'allows ex units and leading-dot decimal dimensions' do
          html = '<img src="example.jpg" style="width: 20ex; height: .5in;">'
          doc = filter(html, context)

          expect(doc.at_css('img')['style']).to eq 'width: 20ex; height: .5in'
        end

        it 'allows width and height style on figure and div.figure' do
          html = <<~HTML
            <figure style="width: 50%;">
              <img src="example.jpg">
              <figcaption>Caption</figcaption>
            </figure>
            <div class="figure" style="width: 400px;">
              <img src="example.jpg">
              <p class="caption">Caption</p>
            </div>
          HTML
          doc = filter(html, context)

          expect(doc.at_css('figure')['style']).to eq 'width: 50%'
          expect(doc.at_css('div.figure')['style']).to eq 'width: 400px'
        end

        it 'disallows unsafe style properties and values on img, figure, and div.figure #security' do
          html = <<~HTML
            <img src="example.jpg" style="position: fixed; width: 50%; background: red;">
            <figure style="z-index: 999; width: 50%;"></figure>
            <div class="figure" style="position: absolute; height: 100px;"></div>
            <img src="abuse.jpg" style="width: expression(alert(1)); height: 50% !important; width: calc(100% - 10px); width: -10px;">
          HTML
          doc = filter(html, context)

          expect(doc.at_css('img[src="example.jpg"]')['style']).to eq 'width: 50%'
          expect(doc.at_css('figure')['style']).to eq 'width: 50%'
          expect(doc.at_css('div.figure')['style']).to eq 'height: 100px'
          expect(doc.at_css('img[src="abuse.jpg"]')['style']).to be_nil
        end

        it 'disallows style attribute on div without figure class' do
          html = '<div style="width: 50%;">Not a figure</div>'
          doc = filter(html, context)

          expect(doc.at_css('div')['style']).to be_nil
        end

        it 'disallows style attribute on div with figure and unsafe classes' do
          html = '<div class="figure other-class" style="width: 50%;">Invalid figure</div>'
          doc = filter(html, context)

          expect(doc.at_css('div')['style']).to be_nil
          expect(doc.at_css('div')['class']).to be_nil
        end

        it 'disallows style attribute on figure with unsafe classes' do
          html = '<figure class="other-class" style="width: 50%;">Invalid figure</figure>'
          doc = filter(html, context)

          expect(doc.at_css('figure')['style']).to be_nil
          expect(doc.at_css('figure')['class']).to be_nil
        end

        it 'removes style attribute when only unsafe style properties are present' do
          html = '<img src="example.jpg" style="color: red; position: fixed;">'
          doc = filter(html, context)

          expect(doc.at_css('img')['style']).to be_nil
        end

        it 'strips max-width and max-height styles while preserving valid width units' do
          html = '<img src="example.jpg" style="max-width: 9999px; max-height: 9999px; width: 10em;">'
          doc = filter(html, context)
          img = doc.at_css('img')

          expect(img['style']).to eq 'width: 10em'
          expect(img['style']).not_to include('max-')
        end

        it 'preserves text-align style on th and td elements' do
          html = '<table><tr><th style="text-align: center">H</th><td style="text-align: right">D</td></tr></table>'
          doc = filter(html, context)

          expect(doc.at_css('th')['style']).to eq 'text-align: center'
          expect(doc.at_css('td')['style']).to eq 'text-align: right'
        end

        it 'allows style attribute on figure and div with allowed alignment classes' do
          html = <<~HTML
            <figure class="align-center" style="width: 50%;">Figure</figure>
            <div class="figure align-right" style="width: 400px;">Div</div>
          HTML
          doc = filter(html, context)

          expect(doc.at_css('figure')['style']).to eq 'width: 50%'
          expect(doc.at_css('figure')['class']).to eq 'align-center'
          expect(doc.at_css('div')['style']).to eq 'width: 400px'
          expect(doc.at_css('div')['class']).to eq 'figure align-right'
        end
      end
    end

    it 'allows `span` elements' do
      exp = act = %q(<span>Hello</span>)
      expect(filter(act).to_html).to eq exp
    end

    it 'allows `abbr` elements' do
      exp = act = %q(<abbr title="HyperText Markup Language">HTML</abbr>)
      expect(filter(act).to_html).to eq exp
    end

    it 'disallows the `name` attribute globally, allows on `a`' do
      html = <<~HTML
        <img name="getElementById" src="">
        <span name="foo" class="bar">Hi</span>
        <a name="foo" class="bar">Bye</a>
      HTML

      doc = filter(html)

      expect(doc.at_css('img')).not_to have_attribute('name')
      expect(doc.at_css('span')).not_to have_attribute('name')
      expect(doc.at_css('a')).to have_attribute('name')
    end

    it 'allows `summary` elements' do
      exp = act = '<summary>summary line</summary>'
      expect(filter(act).to_html).to eq exp
    end

    it 'allows `details` elements' do
      exp = act = '<details>long text goes here</details>'
      expect(filter(act).to_html).to eq exp
    end

    it 'allows `rel=license` in links' do
      exp = act = '<a rel="license" href="http://example.com">rel-license</a>'
      expect(filter(act).to_html).to eq exp
    end

    it 'allows `data-math-style` attribute on `span`, code` and `pre` elements' do
      html = <<-HTML
      <span class="code" data-math-style="inline">something</span>
      <pre class="code" data-math-style="inline">something</pre>
      <code class="code" data-math-style="inline">something</code>
      <div class="code" data-math-style="inline">something</div>
      HTML

      output = <<-HTML
      <span data-math-style="inline">something</span>
      <pre data-math-style="inline">something</pre>
      <code data-math-style="inline">something</code>
      <div>something</div>
      HTML

      expect(filter(html).to_html).to eq(output)
    end

    it 'allows `data-placeholder` attributes on `span`, `a` and `img` elements' do
      html = <<-HTML
      <span class="code" data-placeholder="true">something</span>
      <a href="example.com" class="code" data-placeholder="true">something</a>
      <img src="example.com" class="code" data-placeholder="true" />
      <div data-placeholder-text="true" data-placeholder="true">something</div>
      HTML

      output = <<-HTML
      <span data-placeholder="true">something</span>
      <a href="example.com" data-placeholder="true">something</a>
      <img src="example.com" data-placeholder="true">
      <div>something</div>
      HTML

      expect(filter(html).to_html).to eq(output)
    end

    it 'allows the `data-sourcepos` attribute globally' do
      exp = %q(<p data-sourcepos="1:1-1:10">foo/bar.md</p>)
      act = filter(exp)

      expect(act.to_html).to eq exp
    end

    describe 'footnotes' do
      it 'allows the footnote attributes' do
        html = <<~HTML
          <section data-footnotes>
          <a href="#fn-first" id="fnref-first" data-footnote-ref data-footnote-backref data-footnote-backref-idx>foo/bar.md</a>
          </section>
        HTML

        act = filter(html)
        section = act.at_css('section')
        link = act.at_css('a')

        expect(section.has_attribute?('data-footnotes')).to be true
        expect(link['href']).to eq('#fn-first')
        expect(link['id']).to eq('fnref-first')
        expect(link.has_attribute?('data-footnote-ref')).to be true
        expect(link.has_attribute?('data-footnote-backref')).to be true
        expect(link.has_attribute?('data-footnote-backref-idx')).to be true
      end

      it 'allows correct footnote id property on links' do
        exp = %q(<a href="#fn-first" id="fnref-first">foo/bar.md</a>)
        act = filter(exp)

        expect(act.to_html).to eq exp
      end

      it 'allows correct footnote id property on li element' do
        exp = %q(<ol><li id="fn-last">footnote</li></ol>)
        act = filter(exp)

        expect(act.to_html).to eq exp
      end

      it 'removes invalid id for footnote links' do
        exp = %q(<a href="#fn1">link</a>)

        %w[fnrefx test xfnref-1].each do |id|
          act = filter(%(<a href="#fn1" id="#{id}">link</a>))

          expect(act.to_html).to eq exp
        end
      end

      it 'removes invalid id for footnote li' do
        exp = %q(<ol><li>footnote</li></ol>)

        %w[fnx test xfn-1].each do |id|
          act = filter(%(<ol><li id="#{id}">footnote</li></ol>))

          expect(act.to_html).to eq exp
        end
      end
    end

    describe 'heading anchors' do
      it 'allows id property on headings' do
        exp = %q(<h1 id="user-content-this-is-a-header"></h1>)
        act = filter(exp)

        expect(act.to_html).to eq exp
      end

      it 'removes id property for non-user-content links' do
        act = filter(%q(<h1 id="this-is-a-header"></h1>))
        exp = %q(<h1></h1>)

        expect(act.to_html).to eq exp
      end
    end

    describe 'description term anchors' do
      def filtered_dt(id)
        fragment = Nokogiri::HTML::DocumentFragment.new(Nokogiri::HTML::Document.new)
        dl = fragment.document.create_element('dl')
        dl.add_child(fragment.document.create_element('dt', 'Term', id: id))
        fragment.add_child(dl)
        filter(fragment).at_css('dt')
      end

      it 'keeps user-content ids' do
        expect(filtered_dt('user-content-term')['id']).to eq('user-content-term')
      end

      it 'removes other ids' do
        expect(filtered_dt('term').key?('id')).to be(false)
      end
    end

    describe 'remove_unsafe_classes' do
      # rubocop:disable Layout/LineLength -- keep table rows on one line
      where(:html, :sanitized) do
        %q(<a href="#this-is-a-header" class="anchor"></a>) | %q(<a href="#this-is-a-header" class="anchor"></a>)
        %q(<a href="#this-is-a-header" class="some-other-class anchor"></a>) | %q(<a href="#this-is-a-header"></a>)

        %q(<div class="markdown-alert markdown-alert-note"></div>) | %q(<div class="markdown-alert markdown-alert-note"></div>)
        %q(<div class="markdown-alert markdown-alert-tip"></div>) | %q(<div class="markdown-alert markdown-alert-tip"></div>)
        %q(<div class="markdown-alert markdown-alert-important"></div>) | %q(<div class="markdown-alert markdown-alert-important"></div>)
        %q(<div class="markdown-alert markdown-alert-warning"></div>) | %q(<div class="markdown-alert markdown-alert-warning"></div>)
        %q(<div class="markdown-alert markdown-alert-caution"></div>) | %q(<div class="markdown-alert markdown-alert-caution"></div>)
        %q(<div class="other_class markdown-alert markdown-alert-caution"></div>) | %q(<div></div>)

        %q(<p class="markdown-alert-title"></p>) | %q(<p class="markdown-alert-title"></p>)
        %q(<p class="markdown-alert-title other_class"></p>) | %q(<p></p>)

        %q(<span class="idiff left right deletion addition"></span>) | %q(<span class="idiff left right deletion addition"></span>)
        %q(<span class="idiff left addition"></span>) | %q(<span class="idiff left addition"></span>)
        %q(<span class="idiff left addition other_class"></span>) | %q(<span></span>)
        %q(<span class="left addition"></span>) | %q(<span></span>)

        %q(<code class="idiff"></code>) | %q(<code class="idiff"></code>)
        %q(<code class="other_class"></code>) | %q(<code></code>)

        %q(<ul class="task-list"></ul>) | %q(<ul class="task-list"></ul>)
        %q(<ul class="other-list"></ul>) | %q(<ul></ul>)

        %q(<ol class="task-list"></ol>) | %q(<ol class="task-list"></ol>)
        %q(<ol class="other-list"></ol>) | %q(<ol></ol>)

        %q(<ul><li class="task-list-item"></li></ul>) | %q(<ul><li class="task-list-item"></li></ul>)
        %q(<ul><li class="inapplicable task-list-item"></li></ul>) | %q(<ul><li class="inapplicable task-list-item"></li></ul>)
        %q(<ul><li class="other task-list-item"></li></ul>) | %q(<ul><li></li></ul>)

        %q(<ul><li><input type="checkbox" class="task-list-item-checkbox"></li></ul>) | %q(<ul><li><input type="checkbox" class="task-list-item-checkbox"></li></ul>)
        %q(<ul><li><input type="checkbox" class="other-checkbox"></li></ul>) | %q(<ul><li></li></ul>)

        %(<table><tr><th class="task-table-item"><input type="checkbox" class="task-list-item-checkbox"></th></tr></table>) | %(<table><tbody><tr><th class="task-table-item"><input type="checkbox" class="task-list-item-checkbox"></th></tr></tbody></table>)
        %(<table><tr><th class="other-class"><input type="checkbox" class="other-checkbox"></th></tr></table>) | %(<table><tbody><tr><th></th></tr></tbody></table>)

        %q(<div class="figure"></div>) | %q(<div></div>)
        %q(<figure class="figure"></figure>) | %q(<figure></figure>)
        %q(<p class="caption"></p>) | %q(<p></p>)
      end
      # rubocop:enable Layout/LineLength

      with_them do
        it 'removes classes' do
          act = filter(html)

          expect(act.to_html).to eq_html sanitized
        end
      end

      context 'when allow_image_dimensions is enabled' do
        where(:html, :sanitized) do
          %q(<div class="figure"></div>) | %q(<div class="figure"></div>)
          %q(<div class="align-center figure"></div>) | %q(<div class="align-center figure"></div>)
          %q(<div class="figure other-class"></div>) | %q(<div></div>)
          %q(<div class=""></div>) | %q(<div></div>)

          %q(<figure class="figure"></figure>) | %q(<figure class="figure"></figure>)
          %q(<figure class="align-center"></figure>) | %q(<figure class="align-center"></figure>)
          %q(<figure class="other-class"></figure>) | %q(<figure></figure>)
          %q(<figure class=""></figure>) | %q(<figure></figure>)

          %q(<p class="caption"></p>) | %q(<p class="caption"></p>)
          %q(<p class="caption other-class"></p>) | %q(<p></p>)
          %q(<p class=""></p>) | %q(<p></p>)
        end

        with_them do
          it 'preserves allowed RST figure and caption classes' do
            act = filter(html, allow_image_dimensions: true)

            expect(act.to_html).to eq_html sanitized
          end
        end
      end
    end

    describe 'image attributes' do
      def filtered(name, context = {}, **html_attributes)
        fragment = Nokogiri::HTML::DocumentFragment.new(Nokogiri::HTML::Document.new)
        fragment.add_child(fragment.document.create_element(name, **html_attributes))
        filter(fragment, context).at_css(name)
      end

      def filtered_img(context = {}, **html_attributes)
        filtered('img', context, src: 'example.jpg', **html_attributes)
      end

      describe 'classes' do
        context 'when a float class is given' do
          where(:classes, :normalized) do
            'float-right'                  | %w[glfm-float-right]
            'float-left'                   | %w[glfm-float-left]
            'float-none'                   | %w[glfm-float-none]
            'glfm-float-right'             | %w[glfm-float-right]
            'glfm-float-left'              | %w[glfm-float-left]
            'glfm-float-none'              | %w[glfm-float-none]
            'other-class float-right'      | %w[glfm-float-right]
            'float-right glfm-float-right' | %w[glfm-float-right]
            'float-left float-right'       | %w[glfm-float-left glfm-float-right]
          end

          with_them do
            it 'keeps only the normalized float classes' do
              expect(filtered_img(class: classes).classes).to eq(normalized)
            end
          end
        end

        context 'when allow_image_dimensions is enabled' do
          where(:classes, :normalized) do
            'align-center' | %w[align-center]
            'align-left'   | %w[glfm-float-left]
            'align-right'  | %w[glfm-float-right]
          end

          with_them do
            it 'maps RST alignment classes' do
              expect(filtered_img({ allow_image_dimensions: true }, class: classes).classes).to eq(normalized)
            end
          end
        end

        context 'when no float class is given' do
          where(classes: ['other-class', 'gl-float-right lazy', 'align-right', ''])

          with_them do
            it 'removes the attribute' do
              expect(filtered_img(class: classes).key?('class')).to be(false)
            end
          end
        end
      end

      describe 'controlslist' do
        it 'keeps nodownload' do
          expect(filtered_img(controlslist: 'nodownload')['controlslist']).to eq('nodownload')
        end

        context 'when the value is not nodownload' do
          where(value: %w[nofullscreen nodownloadextra NODOWNLOAD])

          with_them do
            it 'removes it' do
              expect(filtered_img(controlslist: value).key?('controlslist')).to be(false)
            end
          end
        end

        it 'removes it from other elements' do
          link = filtered('a', href: 'https://example.com', controlslist: 'nodownload')

          expect(link.key?('controlslist')).to be(false)
        end
      end

      describe 'width and height' do
        it 'keeps them as given' do
          img = filtered_img(width: '9999em', height: 'auto')

          expect(img.attributes.transform_values(&:value)).to include('width' => '9999em', 'height' => 'auto')
        end
      end
    end

    describe 'tasklist inputs' do
      it 'leaves tasklist inputs' do
        exp = %q(<ul><li><input type="checkbox" class="task-list-item-checkbox"></li></ul>)
        act = filter(exp)

        expect(act.to_html).to eq exp
      end

      it 'leaves data-indeterminate attribute on tasklist inputs' do
        exp = %q(<ul><li><input type="checkbox" class="task-list-item-checkbox" data-indeterminate="true"></li></ul>)
        act = filter(exp)

        expect(act.to_html).to eq_html exp
      end

      it 'removes tasklist inputs outside of lists' do
        exp = %q(<p> Hello</p>)
        act = filter(%q(<p><input type="checkbox" class="task-list-item-checkbox"> Hello</p>))

        expect(act.to_html).to eq exp
      end

      it 'removes non-tasklist class inputs' do
        exp = %q(<ul><li></li></ul>)
        act = filter(%q(<ul><li><input type="checkbox"></li></ul>))

        expect(act.to_html).to eq_html exp
      end

      it 'removes non-tasklist type inputs' do
        exp = %q(<ul><li></li></ul>)
        act = filter(%q(<ul><li><input type="password" class="task-list-item-checkbox"></li></ul>))

        expect(act.to_html).to eq_html exp
      end
    end

    describe 'JSON tables' do
      it 'allows `data-table-*` attributes on `table` elements with valid fields' do
        fields_json = '[{"key":"a","label":"A","sortable":true}]'
        html = <<-HTML
          <table data-table-fields='#{fields_json}' data-table-filter="true" data-table-markdown="true">
          </table>
        HTML

        doc = filter(html)

        expect(doc.at_css('table')['data-table-fields']).to eq fields_json
        expect(doc.at_css('table')['data-table-filter']).to eq 'true'
        expect(doc.at_css('table')['data-table-markdown']).to eq 'true'
      end

      it 'strips extra keys from data-table-fields entries' do
        html = <<-HTML
          <table data-table-fields='[{"key":"a","label":"A","class":"evil","thClass":"bad","variant":"danger"}]'>
          </table>
        HTML

        doc = filter(html)
        fields = Gitlab::Json.safe_parse(doc.at_css('table')['data-table-fields'])

        expect(fields).to eq [{ 'key' => 'a', 'label' => 'A' }]
      end

      it 'removes data-table-fields when value is not valid JSON' do
        html = <<-HTML
          <table data-table-fields="not json">
          </table>
        HTML

        doc = filter(html)

        expect(doc.at_css('table')['data-table-fields']).to be_nil
      end

      it 'removes data-table-fields when value is a JSON object instead of array' do
        html = <<-HTML
          <table data-table-fields='{"key":"a"}'>
          </table>
        HTML

        doc = filter(html)

        expect(doc.at_css('table')['data-table-fields']).to be_nil
      end

      it 'removes data-table-fields when value is an array with non-hash elements' do
        html = <<-HTML
          <table data-table-fields='["string", 123]'>
          </table>
        HTML

        doc = filter(html)

        expect(doc.at_css('table')['data-table-fields']).to be_nil
      end
    end
  end

  it_behaves_like 'does not use pipeline timing check'

  it_behaves_like 'a filter timeout' do
    let(:text) { 'text' }
    let(:expected_result) { described_class::COMPLEX_MARKDOWN_MESSAGE }
    let(:expected_timeout) { described_class::SANITIZATION_RENDER_TIMEOUT }
  end
end
