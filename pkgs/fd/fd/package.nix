{
  package,
}:
package {
  name = "fd";
  uses = [ "cargo" ];
  env.CI_FARM_TEST = "1";
}
