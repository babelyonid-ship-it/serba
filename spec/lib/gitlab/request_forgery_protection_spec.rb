# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::RequestForgeryProtection, :allow_forgery_protection do
  let(:csrf_token) { 'YAYvO6dOQJGvIp/7DnZSa42h8AjB5mp0cXGIBgciby8=' }

  let(:env) do
    {
      'rack.input' => StringIO.new(''),
      'rack.session' => {
        _csrf_token: csrf_token
      }
    }
  end

  before do
    allow(env['rack.session']).to receive_messages(enabled?: true, loaded?: true)
  end

  it 'logs to /dev/null' do
    expect(ActiveSupport::Logger).to receive(:new).with(File::NULL)

    described_class::Controller.new.logger
  end

  describe '.call' do
    # These two run the real Rails check, so they fail if an upgrade stops exempting either method.
    %w[GET HEAD].each do |request_method|
      context "when the request method is #{request_method}" do
        before do
          env['REQUEST_METHOD'] = request_method
        end

        it 'does not raise an exception' do
          expect { described_class.call(env) }.not_to raise_exception
        end
      end
    end

    context 'when the request method is POST' do
      before do
        env['REQUEST_METHOD'] = 'POST'
      end

      context 'when the CSRF token is valid' do
        before do
          env['HTTP_X_CSRF_TOKEN'] = csrf_token
        end

        it 'does not raise an exception' do
          expect { described_class.call(env) }.not_to raise_exception
        end
      end

      context 'when the CSRF token is invalid' do
        before do
          env['HTTP_X_CSRF_TOKEN'] = 'foo'
        end

        it 'raises an ActionController::InvalidAuthenticityToken exception' do
          expect { described_class.call(env) }.to raise_exception(ActionController::InvalidAuthenticityToken)
        end
      end
    end
  end

  describe '.verified?' do
    it 'does not modify the env' do
      env['REQUEST_METHOD'] = "GET"
      expect { described_class.verified?(env) }.not_to change { env }
    end

    it 'only adds the Rack form parse results to the env' do
      env['REQUEST_METHOD'] = 'POST'

      expect { described_class.verified?(env) }
        .not_to change { env.reject { |key, _| key.start_with?('rack.request.') || key == Rack::RACK_TEMPFILES } }
    end

    context 'when request_method is given' do
      before do
        env['REQUEST_METHOD'] = 'GET'
      end

      it 'verifies the request as that method' do
        expect(described_class.verified?(env, request_method: 'POST')).to be_falsey
      end

      it 'returns true with a valid CSRF token' do
        env['HTTP_X_CSRF_TOKEN'] = csrf_token

        expect(described_class.verified?(env, request_method: 'POST')).to be_truthy
      end
    end

    %w[GET HEAD].each do |request_method|
      context "when the request method is #{request_method}" do
        before do
          env['REQUEST_METHOD'] = request_method
        end

        it 'returns true without dispatching the controller' do
          expect(described_class).not_to receive(:call)

          expect(described_class.verified?(env)).to be_truthy
        end

        context 'when the CSRF token is invalid' do
          before do
            env['HTTP_X_CSRF_TOKEN'] = 'foo'
          end

          it 'still returns true' do
            expect(described_class.verified?(env)).to be_truthy
          end
        end
      end
    end

    context 'when the request method is POST' do
      before do
        env['REQUEST_METHOD'] = 'POST'
      end

      context 'when the CSRF token is valid' do
        before do
          env['HTTP_X_CSRF_TOKEN'] = csrf_token
        end

        it 'returns true' do
          expect(described_class.verified?(env)).to be_truthy
        end
      end

      context 'when the CSRF token is valid and in the body' do
        before do
          env['rack.input'] = StringIO.new("authenticity_token=#{csrf_token}")
        end

        it 'returns true' do
          expect(described_class.verified?(env)).to be_truthy
        end

        it 'leaves the body params for later readers' do
          described_class.verified?(env)

          expect(Rack::Request.new(env).POST).to eq('authenticity_token' => csrf_token)
        end

        it 'leaves the input at the start for apps that read the raw body' do
          described_class.verified?(env)

          expect(env['rack.input'].read).to eq("authenticity_token=#{csrf_token}")
        end
      end

      context 'when Rack reads the body without rewinding it' do
        before do
          env['rack.input'] = StringIO.new("authenticity_token=#{csrf_token}")
          # Simulate Rack 3, which reads the body without rewinding it. Rack 2 rewinds it itself.
          allow_next_instance_of(Rack::Request) do |request|
            allow(request).to receive(:params) { env['rack.input'].read && {} }
          end
        end

        it 'leaves the input at the start for apps that read the raw body' do
          described_class.verified?(env)

          expect(env['rack.input'].read).to eq("authenticity_token=#{csrf_token}")
        end
      end

      context 'when the CSRF token is invalid' do
        before do
          env['HTTP_X_CSRF_TOKEN'] = 'foo'
        end

        it 'returns false' do
          expect(described_class.verified?(env)).to be_falsey
        end
      end

      context 'when there is no CSRF token' do
        it 'returns false' do
          expect(described_class.verified?(env)).to be_falsey
        end
      end

      context 'when the input cannot be rewound' do
        before do
          env['CONTENT_TYPE'] = 'application/json'
          env['rack.input'] = instance_double(StringIO, read: '', gets: nil, each: nil)
        end

        it 'returns false without rewinding the input' do
          expect(described_class.verified?(env)).to be_falsey
        end
      end
    end
  end
end
