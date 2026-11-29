require "bundler/gem_tasks"
require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test"
  t.pattern = "test/**/*_test.rb"
  t.warning = false
end

desc "Run the JavaScript helper tests under Node"
task :test_js do
  sh "node --test test/javascript/"
end

task default: %i[test test_js]
