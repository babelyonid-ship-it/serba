# frozen_string_literal: true

require 'spec_helper'
require "rack/test"

RSpec.describe Gitlab::Middleware::HandleMalformedStrings do
  include GitHttpHelpers

  let(:null_byte) { "\u0000" }
  let(:escaped_null_byte) { "%00" }
  let(:invalid_string) { "mal\xC0formed" }
  let(:escaped_invalid_string) { "mal%c0formed" }
  let(:error_400) { [400, { 'Content-Type' => 'text/plain' }, ['Bad Request']] }
  let(:app) { instance_double(Proc) }

  subject { described_class.new(app) }

  before do
    allow(app).to receive(:call) do |args|
      args
    end
  end

  def env_for(params = {})
    Rack::MockRequest.env_for('/', { params: params })
  end

  context 'with a malformed form body' do
    using RSpec::Parameterized::TableSyntax

    let(:truncated_multipart) { "--AaB03x\r\ncontent-disposition: form-data; name=\"name\"\r\n\r\nvalue" }
    let(:form) { 'application/x-www-form-urlencoded' }
    let(:multipart) { 'multipart/form-data; boundary=AaB03x' }

    # rack_3 covers the Rack 3 path, where Rack raises its own errors before Rails wraps them.
    where(:rack_3, :description, :body, :content_type) do
      false | 'an invalid percent-encoding'     | 'name=%'                   | ref(:form)
      false | 'a parameter type conflict'       | 'name[]=1&name[key]=2'     | ref(:form)
      false | 'nesting that is too deep'        | "name#{'[a]' * 101}=1"     | ref(:form)
      false | 'a truncated multipart body'      | ref(:truncated_multipart)  | ref(:multipart)
      true  | 'an invalid percent-encoding'     | 'name=%'                   | ref(:form)
      true  | 'a parameter type conflict'       | 'name[]=1&name[key]=2'     | ref(:form)
      true  | 'nesting that is too deep'        | "name#{'[a]' * 101}=1"     | ref(:form)
      true  | 'a truncated multipart body'      | ref(:truncated_multipart)  | ref(:multipart)
    end

    with_them do
      before do
        stub_const("#{described_class}::RACK_3", rack_3)
      end

      it 'rejects the request' do
        env = Rack::MockRequest.env_for('/', method: 'POST', input: body, 'CONTENT_TYPE' => content_type)

        expect(subject.call(env)).to eq error_400
      end
    end
  end

  it 'leaves the body params for the app' do
    env = Rack::MockRequest.env_for('/', method: 'POST', params: { 'name' => 'value' })

    subject.call(env)

    expect(Rack::Request.new(env).POST).to eq('name' => 'value')
  end

  it 'leaves the input at the start for apps that read the raw body' do
    env = Rack::MockRequest.env_for('/', method: 'POST', params: { 'name' => 'value' })

    subject.call(env)

    expect(env[Rack::RACK_INPUT].read).to eq('name=value')
  end

  context 'in the URL' do
    it 'rejects null bytes' do
      # We have to create the env separately or Rack::MockRequest complains about invalid URI
      env = env_for
      env['PATH_INFO'] = "/someplace/witha#{null_byte}nullbyte"

      expect(subject.call(env)).to eq error_400
    end

    it 'rejects escaped null bytes' do
      # We have to create the env separately or Rack::MockRequest complains about invalid URI
      env = env_for
      env['PATH_INFO'] = "/someplace/withan#{escaped_null_byte}escaped nullbyte"

      expect(subject.call(env)).to eq error_400
    end

    it 'rejects malformed strings' do
      # We have to create the env separately or Rack::MockRequest complains about invalid URI
      env = env_for
      env['PATH_INFO'] = "/someplace/with_an/#{invalid_string}"

      expect(subject.call(env)).to eq error_400
    end

    it 'rejects escaped malformed strings' do
      # We have to create the env separately or Rack::MockRequest complains about invalid URI
      env = env_for
      env['PATH_INFO'] = "/someplace/with_an/#{escaped_invalid_string}"

      expect(subject.call(env)).to eq error_400
    end
  end

  context 'in the referer header' do
    it 'rejects malformed strings' do
      env = env_for
      env['HTTP_REFERER'] = invalid_string

      expect(subject.call(env)).to eq error_400
    end
  end

  context 'with POST request' do
    let(:request_env) do
      Rack::MockRequest.env_for(
        '/',
        method: 'POST',
        input: input,
        'CONTENT_TYPE' => 'application/json'
      )
    end

    let(:params) { { method: 'POST' } }

    context 'with valid JSON' do
      let(:input) { %({"hello": "world"}) }

      it 'returns no error' do
        env = request_env

        expect(subject.call(env)).not_to eq error_400
      end
    end

    context 'with bad JSON' do
      let(:input) { "{ bad json }" }

      it 'rejects bad JSON with 400 error' do
        env = request_env

        expect(subject.call(env)).to eq error_400
      end
    end
  end

  context 'in authorization headers' do
    let(:problematic_input) { null_byte }

    shared_examples 'rejecting invalid input' do
      it 'rejects problematic input in the password' do
        env = env_for.merge(auth_env("username", "password#{problematic_input}encoded", nil))

        expect(subject.call(env)).to eq error_400
      end

      it 'rejects problematic input in the username' do
        env = env_for.merge(auth_env("username#{problematic_input}", "passwordencoded", nil))

        expect(subject.call(env)).to eq error_400
      end

      it 'rejects problematic input in non-basic-auth tokens' do
        env = env_for.merge('HTTP_AUTHORIZATION' => "GL-Geo hello#{problematic_input}world")

        expect(subject.call(env)).to eq error_400
      end
    end

    it_behaves_like 'rejecting invalid input' do
      let(:problematic_input) { null_byte }
    end

    it_behaves_like 'rejecting invalid input' do
      let(:problematic_input) { invalid_string }
    end

    it_behaves_like 'rejecting invalid input' do
      let(:problematic_input) { "\xC3" }
    end

    it 'does not reject correct non-basic-auth tokens' do
      # This token is known to include a null-byte when we were to try to decode it
      # as Base64, while it wasn't encoded at such.
      special_token = 'GL-Geo ta8KakZWpu0AcledQ6n0:eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJkYXRhIjoie1wic2NvcGVcIjpcImdlb19hcGlcIn0iLCJqdGkiOiIwYWFmNzVlYi1lNWRkLTRkZjEtODQzYi1lM2E5ODhhNDMwMzIiLCJpYXQiOjE2MDQ3MDI4NzUsIm5iZiI6MTYwNDcwMjg3MCwiZXhwIjoxNjA0NzAyOTM1fQ.NcgDipDyxSP5uSzxc01ylzH4GkTxJRflNNjT7U6fpg4'
      expect(Base64.decode64(special_token)).to include(null_byte)

      env = env_for.merge('HTTP_AUTHORIZATION' => special_token)

      expect(subject.call(env)).not_to eq error_400
    end

    it 'does not reject correct encoded password with special characters' do
      env = env_for.merge(auth_env("username", "RçKszEwéC5kFnû∆f243fycGu§Gh9ftDj!U", nil))

      expect(subject.call(env)).not_to eq error_400
    end
  end

  context 'in params' do
    shared_examples_for 'checks params' do
      it 'rejects bad params in a top level param' do
        env = env_for(name: "null#{problematic_input}byte")

        expect(subject.call(env)).to eq error_400
      end

      it "rejects bad params for hashes with strings" do
        env = env_for(name: { inner_key: "I am #{problematic_input} bad" })

        expect(subject.call(env)).to eq error_400
      end

      it "rejects bad params for arrays with strings" do
        env = env_for(name: ["I am #{problematic_input} bad"])

        expect(subject.call(env)).to eq error_400
      end

      it "rejects bad params for arrays containing hashes with string values" do
        env = env_for(
          name: [
            {
              inner_key: "I am #{problematic_input} bad"
            }
          ])

        expect(subject.call(env)).to eq error_400
      end
    end

    context 'with null byte' do
      let(:problematic_input) { null_byte }

      it_behaves_like 'checks params'

      it "gives up and does not reject too deeply nested params" do
        env = env_for(
          name: [
            {
              inner_key: { deeper_key: [{ hash_inside_array_key: "I am #{problematic_input} bad" }] }
            }
          ])

        expect(subject.call(env)).not_to eq error_400
      end
    end

    context 'with malformed strings' do
      it_behaves_like 'checks params' do
        let(:problematic_input) { invalid_string }
      end
    end
  end

  context 'without problematic input' do
    it "does not error for strings" do
      env = env_for(name: "safe name")

      expect(subject.call(env)).not_to eq error_400
    end

    it "does not error with no params" do
      env = env_for

      expect(subject.call(env)).not_to eq error_400
    end
  end

  context 'when request validation is disabled' do
    before do
      stub_env('DISABLE_REQUEST_VALIDATION', '1')
    end

    it 'does not reject malformed strings' do
      env = env_for
      env['PATH_INFO'] = "/someplace/witha#{null_byte}nullbyte"

      expect(subject.call(env)).not_to eq error_400
    end
  end

  # Rack 2 skips parsing the form in the request env, so stub the check to cover the Rack 3 path.
  context 'when the form is parsed in the request env' do
    before do
      stub_const("#{described_class}::RACK_3", true)
    end

    it 'caches the parsed form and leaves the input at the start', :aggregate_failures do
      env = Rack::MockRequest.env_for('/', method: 'POST', params: { 'name' => 'value' })

      expect(subject.call(env)).not_to eq error_400
      expect(env['rack.request.form_hash']).to eq('name' => 'value')
      expect(env[Rack::RACK_INPUT].read).to eq('name=value')
    end

    it 'rewinds the input before the next reader' do
      env = Rack::MockRequest.env_for('/', method: 'POST', params: { 'name' => 'value' })
      # Simulate Rack 3, which reads the body without rewinding it. Rack 2 rewinds it itself.
      allow_next_instance_of(Rack::Request) do |request|
        allow(request).to receive(:POST) { env[Rack::RACK_INPUT].read && {} }
      end

      expect(ActionDispatch::Request).to receive(:new).and_wrap_original do |original, request_env|
        expect(request_env[Rack::RACK_INPUT].pos).to eq(0)
        original.call(request_env)
      end

      subject.call(env)
    end

    it 'accepts an input that cannot be rewound' do
      env = Rack::MockRequest.env_for('/')
      env[Rack::RACK_INPUT] = instance_double(StringIO, read: '', gets: nil, each: nil)

      expect(subject.call(env)).not_to eq error_400
    end
  end

  it 'only adds the Rack form parse results to the env' do
    env = Rack::MockRequest.env_for('/', method: 'POST', params: { 'name' => 'value' })

    expect { subject.call(env) }
      .not_to change { env.reject { |key, _| key.start_with?('rack.request.') || key == Rack::RACK_TEMPFILES } }
  end

  it 'leaves the multipart params as Rack parsed them', :aggregate_failures do
    boundary = 'AaB03x'
    body = "--#{boundary}\r\ncontent-disposition: form-data; name=\"items[][name]\"\r\n\r\na\r\n" \
      "--#{boundary}\r\ncontent-disposition: form-data; name=\"files[]\"; filename=\"f.txt\"\r\n" \
      "content-type: text/plain\r\n\r\nhello\r\n--#{boundary}--\r\n"
    env = Rack::MockRequest.env_for('/', method: 'PUT', input: body,
      'CONTENT_TYPE' => "multipart/form-data; boundary=#{boundary}")

    subject.call(env)
    params = Rack::Request.new(env).POST

    expect(params['items'].first).not_to be_a(ActiveSupport::HashWithIndifferentAccess)
    expect(params['files'].first).not_to be_a(ActionDispatch::Http::UploadedFile)
  end
end
