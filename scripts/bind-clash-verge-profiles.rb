#!/usr/bin/env ruby

require 'tempfile'
require 'yaml'
require 'tmpdir'

index, merge, rules, remote_list, group, source, template, directory = ARGV
abort 'expected index, two enhancement IDs, remote list, group, templates and profile directory' unless directory
remotes = remote_list.split
ids = [merge, rules] + remotes
abort 'invalid or duplicate Clash profile UID' unless ids.uniq == ids && ids.all? { |id| id.match?(/\A[a-zA-Z0-9]+\z/) }
abort 'invalid proxy group' if group.strip.empty? || group.match?(/[,\p{Cc}\p{Zl}\p{Zp}]/)
abort 'unsafe profile directory' if File.symlink?(directory) || File.symlink?(File.dirname(index))
abort 'missing or linked Clash index' unless File.file?(index) && !File.symlink?(index)

# Avoid printing parser diagnostics containing subscription URLs.
def parse(text)
  YAML.safe_load(text)
rescue Psych::Exception
  abort 'unsupported or invalid Clash YAML'
end

original = File.binread(index).force_encoding('UTF-8')
profiles = parse(original)
items = profiles['items'] if profiles.is_a?(Hash)
abort 'invalid Clash profile list' unless items.is_a?(Array) && items.all? { |i| i.is_a?(Hash) }

def resolve(items, uid, kind)
  matches = items.select do |item|
    item['uid'].to_s.casecmp?(uid) ||
      (kind != 'remote' && File.basename(item['file'].to_s).casecmp?("#{uid}.yaml"))
  end
  item = matches.first
  abort "invalid or ambiguous #{kind} mapping" unless matches.size == 1 && item['type'] == kind && item['uid'] == uid
  return item if kind == 'remote'
  abort "unexpected #{kind} filename" unless item['file'] == "#{uid}.yaml"
end

resolve(items, merge, 'merge')
resolve(items, rules, 'rules')
updated = 0
remotes.each do |uid|
  remote = resolve(items, uid, 'remote')
  option = remote['option'] ||= {}
  abort 'invalid remote profile option' unless option.is_a?(Hash)
  next if option['merge'] == merge && option['rules'] == rules
  option['merge'] = merge
  option['rules'] = rules
  updated += 1
end

merge_path = File.join(directory, "#{merge}.yaml")
rules_path = File.join(directory, "#{rules}.yaml")
abort 'linked or missing rules profile' unless !File.symlink?(rules_path) && File.file?(rules_path)
linked = File.symlink?(merge_path)
if linked
  abort 'unexpected merge link' unless File.readlink(merge_path) == source
else
  abort 'missing merge profile' unless File.file?(merge_path)
end

# Substitute parsed strings so that quotes, slash and YAML punctuation are literal.
config = parse(File.read(template))
config.fetch('prepend').each { |rule| rule.gsub!('__PROXY_GROUP__') { group } }
rendered = YAML.dump(config)
changes = {}
changes[merge_path] = [File.binread(merge_path), nil] unless linked
previous_rules = File.binread(rules_path).force_encoding('UTF-8')
changes[rules_path] = [previous_rules, rendered] unless previous_rules == rendered
changes[index] = [original, YAML.dump(profiles)] if updated.positive?

unless changes.empty?
  backup = Dir.mktmpdir('dotfiles-backup-', File.dirname(index))
  puts "Private Clash backup: #{backup}"
  changes.each do |path, (old, _)|
    File.open(File.join(backup, File.basename(path)), 'wbx', 0600) { |f| f.write(old); f.fsync }
  end
  changes.each do |path, (old, data)|
    abort 'Clash file changed during sync' if File.symlink?(path) || File.binread(path) != old.b
    if data
      Tempfile.create(['dotfiles-', '.yaml'], File.dirname(path)) do |file|
        file.binmode
        file.write(data)
        file.fsync
        file.close
        File.rename(file.path, path)
      end
    else
      Dir.mktmpdir('dotfiles-link-', directory) do |stage|
        link = File.join(stage, 'merge')
        File.symlink(source, link)
        File.rename(link, path)
      end
    end
  end
end

puts "Bound #{updated} Clash Verge remote profile(s) to merge=#{merge}, rules=#{rules}."
