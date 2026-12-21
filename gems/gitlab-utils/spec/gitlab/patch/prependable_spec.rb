# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Patch::Prependable do
  before do
    @prepended_modules = []
  end

  let(:ee) do
    # So that block in Module.new could see them
    prepended_modules = @prepended_modules

    Module.new do
      extend ActiveSupport::Concern

      class_methods do
        def class_name
          super.tr('C', 'E')
        end
      end

      this = self
      prepended do
        prepended_modules << [self, this]
      end

      def name
        super.tr('c', 'e')
      end
    end
  end

  let(:ce) do
    # So that block in Module.new could see them
    prepended_modules = @prepended_modules
    ee_ = ee

    Module.new do
      extend ActiveSupport::Concern
      prepend ee_

      class_methods do
        def class_name
          'CE'
        end
      end

      this = self
      prepended do
        prepended_modules << [self, this]
      end

      def name
        'ce'
      end
    end
  end

  describe 'a class including a concern prepending a concern' do
    subject(:klass) { Class.new.include(ce) }

    it 'returns values from prepended module ee' do
      expect(klass.new.name).to eq('ee')
      expect(klass.class_name).to eq('EE')
    end

    it 'has the expected ancestors' do
      expect(klass.ancestors.take(3)).to eq([klass, ee, ce])
      expect(klass.singleton_class.ancestors.take(3))
        .to eq([klass.singleton_class,
          ee.const_get(:ClassMethods, false),
          ce.const_get(:ClassMethods, false)])
    end

    it 'prepends only once even if called twice' do
      2.times { ce.prepend(ee) }

      klass

      expect(@prepended_modules).to eq([[ce, ee]])
    end

    context 'overriding methods' do # rubocop:disable RSpec/ContextWording
      before do
        klass.module_eval do
          def self.class_name
            'Custom'
          end

          def name
            'custom'
          end
        end
      end

      it 'returns values from the class' do
        expect(klass.new.name).to eq('custom')
        expect(klass.class_name).to eq('Custom')
      end
    end
  end

  describe 'a class prepending a concern prepending a concern' do
    subject(:klass) { Class.new.prepend(ce) }

    it 'returns values from prepended module ee' do
      expect(klass.new.name).to eq('ee')
      expect(klass.class_name).to eq('EE')
    end

    it 'has the expected ancestors' do
      expect(klass.ancestors.take(3)).to eq([ee, ce, klass])
      expect(klass.singleton_class.ancestors.take(3))
        .to eq([ee.const_get(:ClassMethods, false),
          ce.const_get(:ClassMethods, false),
          klass.singleton_class])
    end

    it 'prepends only once' do
      klass.prepend(ce)

      expect(@prepended_modules).to eq([[ce, ee], [klass, ce]])
    end
  end

  describe 'a class prepending a concern' do
    subject(:klass) do
      ee_ = ee

      Class.new do
        prepend ee_

        def self.class_name
          'CE'
        end

        def name
          'ce'
        end
      end
    end

    it 'returns values from prepended module ee' do
      expect(klass.new.name).to eq('ee')
      expect(klass.class_name).to eq('EE')
    end

    it 'has the expected ancestors' do
      expect(klass.ancestors.take(2)).to eq([ee, klass])
      expect(klass.singleton_class.ancestors.take(2))
        .to eq([ee.const_get(:ClassMethods, false),
          klass.singleton_class])
    end

    it 'prepends only once' do
      klass.prepend(ee)

      expect(@prepended_modules).to eq([[klass, ee]])
    end
  end

  describe 'simple case' do
    subject(:klass) do
      foo_ = foo

      Class.new do
        prepend foo_

        def value
          10
        end
      end
    end

    let(:foo) do
      Module.new do
        extend ActiveSupport::Concern

        prepended do
          def self.class_value
            20
          end
        end

        def value
          super * 10
        end
      end
    end

    context 'class methods' do # rubocop:disable RSpec/ContextWording
      it "has a method" do
        expect(klass).to respond_to(:class_value)
      end

      it 'can execute a method' do
        expect(klass.class_value).to eq(20)
      end
    end

    context 'instance methods' do # rubocop:disable RSpec/ContextWording
      it "has a method" do
        expect(klass.new).to respond_to(:value)
      end

      it 'chains a method execution' do
        expect(klass.new.value).to eq(100)
      end
    end
  end

  context 'having two prepended blocks' do # rubocop:disable RSpec/ContextWording
    subject(:mod) do
      Module.new do
        extend ActiveSupport::Concern

        prepended do # rubocop:disable Lint/EmptyBlock
        end

        prepended do # rubocop:disable Lint/EmptyBlock
        end
      end
    end

    it "raises an error" do
      expect { mod }
        .to raise_error(described_class::MultiplePrependedBlocks)
    end
  end

  describe 'the extra hack for override verification' do
    context 'when ENV["STATIC_VERIFICATION"] is not defined' do
      it 'does not extend ClassMethods onto the defining module' do
        expect(ee).not_to respond_to(:class_name)
      end
    end

    context 'when ENV["STATIC_VERIFICATION"] is defined' do
      before do
        stub_env('STATIC_VERIFICATION', 'true')
      end

      it 'does extend ClassMethods onto the defining module' do
        expect(ee).to respond_to(:class_name)
      end
    end
  end
end
