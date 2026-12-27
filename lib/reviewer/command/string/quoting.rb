# frozen_string_literal: true

module Reviewer
  class Command
    class String
      # Keeps a setting's value as plain text, so a shell gives the tool exactly what was written. Only `commands` are
      # shell text.
      module Quoting
        # Text that no shell changes. `$SEED` is replaced before a shell sees it.
        PLAIN = %r{\A(?:[\w\-.,:+/@=%]|\$SEED)+\z}

        private

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text)
          text.match?(PLAIN) ? text : "'#{text.gsub("'") { "'\\''" }}'"
        end
      end
    end
  end
end
