{ package, when }:
package {
  name = "test-cmake";
  version = "1.2";
  source = ./src;
  uses = [ "cmake" ];
  cmake.defs = {
    GREET_GIVEN = when true "yes";
    GREET_ABSENT = when false (throw "not evaluated");
  };
  tests.version = "hello";
}
