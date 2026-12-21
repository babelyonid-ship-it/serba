# frozen_string_literal: true

Psych::Parser.prepend(Gitlab::Patch::PsychParser)
