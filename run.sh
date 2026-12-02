#!/usr/bin/env bash
# localization_core: one entry point for the simulator and the shared code.
#
#   ./run.sh COMMAND [options]
#   ./run.sh COMMAND --help          that command's options
#
# Commands:
#   setup      one time setup of the simulator: Cosys-AirSim, its ROS 2 node,
#              the Antwerp tiles, the Unreal maps            (airsim/setup.sh)
#   sim        Unreal + AirSim's ROS 2 node: fly in Antwerp, a free camera,
#              or any map and settings file                  (airsim/run.sh)
#   keyboard   fly the drone from a terminal, while `sim` runs
#                                                            (airsim/keyboard.sh)
#   weather    change the weather of a running simulator     (airsim/weather.py)
#   evaluate   score a recorded run against the truth (evo)  (airsim/evaluate.py)
#   city       download and convert city tiles again (other centre or radius)
#                                                            (sim/tools/locsim_city.py)
#   test       build and run the unit tests (C++ with ctest, Python), in the
#              ros2 distrobox
#
# Examples:
#   ./run.sh setup
#   ./run.sh sim                         Antwerp, fly with W A S D in the window
#   ./run.sh sim free                    Antwerp, no drone, a free camera
#   ./run.sh sim --rain 0.6 --wind 8@270 rain, wind 8 m/s from the west
#   ./run.sh weather --snow 0.5          while it runs
#   ./run.sh test -R utm                 (options after `test` go to ctest)
#
# Weather (sim and weather): --rain --snow --fog --dust --leaves 0..1, and
# --wind SPEED[@FROM_DEG]: m/s, blowing from that compass direction
# (clockwise from north: 270 = from the west), e.g. --wind 8@270.
#
# The projects (gnss_imu_prediction, drone_localization) have their own
# ./run.sh with their simulations.
#
# Environment: LOCSIM_ROS_BOX (distrobox with ROS 2 Jazzy, default ros2),
# UE_ROOT (Unreal Engine 5.2, default ~/UnrealEngine/5.2).
#
# Adding a command: a line in the case below and one in this list.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
box=${LOCSIM_ROS_BOX:-ros2}
py=$here/airsim/.venv/bin/python  # in the ros2 box: AirSim client, pyproj, evo

usage () { awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "${1:-$0}"; }
wants_help () { local a; for a; do [[ $a == -h || $a == --help ]] && return 0; done; return 1; }
# Runs a command (its arguments kept as they are) in the ros2 box, ROS sourced.
in_box () { distrobox enter "$box" -- bash -c '. /opt/ros/jazzy/setup.bash && exec "$@"' _ "$@"; }
# A shell script's --help is its header comment, printed here so that asking
# never starts it.
script () {
  local file=$1; shift
  if wants_help "$@"; then usage "$file"; exit 0; fi
  exec "$file" "$@"
}

command=${1:-}
[[ $# -gt 0 ]] && shift
case $command in
  setup) script "$here/airsim/setup.sh" "$@" ;;
  sim) script "$here/airsim/run.sh" "$@" ;;
  keyboard) script "$here/airsim/keyboard.sh" "$@" ;;
  weather) in_box "$py" "$here/airsim/weather.py" "$@" ;;
  evaluate) in_box "$py" "$here/airsim/evaluate.py" "$@" ;;
  city) in_box "$py" "$here/sim/tools/locsim_city.py" "$@" ;;
  test)
    if wants_help "$@"; then
      echo "./run.sh test [ctest options]: builds the C++ tests into build-test/ and runs them"
      echo "with ctest (e.g. -R utm, --output-on-failure is on), then the Python tests"
      echo "(test/python), all in the $box distrobox."
      exit 0
    fi
    # Without ROS sourced: only the plain CMake projects, not the ROS programs.
    distrobox enter "$box" -- bash -c 'set -e
      cmake -S "$1" -B "$1/build-test" -DLOCALIZATION_CORE_BUILD_TESTS=ON >/dev/null
      cmake --build "$1/build-test" -j --target tests
      ctest --test-dir "$1/build-test" --output-on-failure "${@:3}"
      for t in "$1"/test/python/test_*.py; do "$2" "$t"; done' _ "$here" "$py" "$@" ;;
  ""|-h|--help|help) usage ;;
  *) echo "unknown command $command" >&2; echo >&2; usage >&2; exit 2 ;;
esac
