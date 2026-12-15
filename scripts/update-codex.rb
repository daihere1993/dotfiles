require "json"
require "open3"
require "tempfile"

REGISTRY = "https://registry.npmjs.org"
PACKAGE = "@openai%2fcodex"

def metadata(release)
  output, status = Open3.capture2(
    "/usr/bin/curl", "--fail", "--silent", "--show-error",
    "--connect-timeout", "5", "--max-time", "20",
    "#{REGISTRY}/#{PACKAGE}/#{release}"
  )
  raise "could not fetch Codex metadata for #{release}" unless status.success?

  JSON.parse(output)
end

def version_parts(version)
  unless version.is_a?(String) && version.match?(/\A\d+\.\d+\.\d+\z/)
    raise "invalid Codex release version"
  end

  version.split(".").map(&:to_i)
end

def git(repository, *arguments)
  Open3.capture2("/usr/bin/git", "-C", repository, *arguments)
end

def commit_upgrade(repository, latest)
  inside, inside_status = git(repository, "rev-parse", "--is-inside-work-tree")
  unless inside_status.success? && inside.strip == "true"
    warn "Codex: skipping commit; #{repository} is not a git repository"
    return
  end

  _, add_status = git(repository, "add", "packages/codex.nix")
  unless add_status.success?
    warn "Codex: could not stage packages/codex.nix; commit the upgrade manually"
    return
  end

  _, diff_status = git(repository, "diff", "--cached", "--quiet", "--", "packages/codex.nix")
  if diff_status.success?
    warn "Codex: nothing to commit for #{latest}"
    return
  end

  _, commit_status = git(
    repository, "commit", "--only", "-m", "chore(codex): bump CLI to #{latest}", "--", "packages/codex.nix"
  )
  unless commit_status.success?
    warn "Codex: commit failed; the upgrade is staged, commit it manually"
    return
  end

  puts "Codex: committed bump to #{latest}"
end

def update(repository)
  definition = File.join(repository, "packages", "codex.nix")
  original = File.read(definition)
  version_line = /^  version = "([^"]+)";$/
  hash_line = /^    hash = "sha512-[A-Za-z0-9+\/]{86}==";$/
  current = original[version_line, 1]
  raise "unexpected Codex package definition" unless current && original.match?(hash_line)

  latest = metadata("latest").fetch("version")
  if (version_parts(latest) <=> version_parts(current)) <= 0
    puts "Codex: keeping #{current} (npm latest: #{latest})"
    return
  end

  release = "#{latest}-darwin-arm64"
  platform = metadata(release)
  dist = platform.fetch("dist")
  hash = dist.fetch("integrity")
  unless platform["version"] == release &&
         dist["tarball"] == "#{REGISTRY}/@openai/codex/-/codex-#{release}.tgz" &&
         hash.match?(/\Asha512-[A-Za-z0-9+\/]{86}==\z/)
    raise "unexpected npm metadata for #{release}"
  end

  Tempfile.create([".codex-update-", ".nix"], File.dirname(definition)) do |candidate|
    candidate.write(original.sub(version_line, %(  version = "#{latest}";))
                            .sub(hash_line, %(    hash = "#{hash}";)))
    candidate.flush
    File.chmod(File.stat(definition).mode & 0o777, candidate.path)
    expression = <<~NIX
      let
        flake = builtins.getFlake (builtins.getEnv "DOTFILES_CODEX_FLAKE");
        pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-darwin;
      in pkgs.callPackage (builtins.toPath (builtins.getEnv "DOTFILES_CODEX_CANDIDATE")) { }
    NIX
    output, status = Open3.capture2(
      { "DOTFILES_CODEX_FLAKE" => repository, "DOTFILES_CODEX_CANDIDATE" => candidate.path },
      "nix", "build", "--impure", "--no-link", "--print-out-paths", "--expr", expression
    )
    raise "candidate package failed to build" unless status.success?

    binary = File.join(output.strip, "bin", "codex")
    installed, version_status = Open3.capture2(binary, "--version")
    unless version_status.success? && installed.strip == "codex-cli #{latest}"
      raise "candidate binary did not report version #{latest}"
    end

    raise "Codex package definition changed during update" unless File.read(definition) == original

    File.rename(candidate.path, definition)
  end
  puts "Codex: #{current} -> #{latest}"
  puts "Codex: review packages/codex.nix before committing manually"
end

def main(arguments)
  if arguments.first == "--commit-only"
    repository = File.realpath(arguments.fetch(1))
    version = arguments.fetch(2)
    raise "invalid Codex release version" unless version.match?(/\A\d+\.\d+\.\d+\z/)

    commit_upgrade(repository, version)
    return
  end

  update(File.realpath(arguments.fetch(0)))
end

begin
  main(ARGV)
rescue KeyError, JSON::ParserError, SystemCallError, RuntimeError => error
  warn "Codex: #{error.message}"
  exit 1
end
