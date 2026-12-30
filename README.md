# zBuilder

A watered down watchexec
An automatic build that watches files from directories of your choice in your project.

    Are you tired of manually switching to another terminal or tab just to build your wonderful project?
    well so am I! just launch this bad boi from another terminal and you dont have to manually shuffle between
    what commands to run, whether to build or run or test, you only need to worry about running and testing
    this tool has the build part covered!

# Note
 - run at project root as it will produce a zBuilder.log where warnings/errors is logged
 - currently only supports linux.

# Usage

``` bash
━┳[navetuvojas@EndeavourLaptop]━[6:19:22]━[/home/navetuvojas/Projects/Zig/zBuilder]
 ┗━🮥 lz
 build.zig
 build.zig.zon
󰂺 README.md
󰣞 src
 test.sh
󰡯 zBuild -> ./zig-out/bin/zBuild
 zBuilder.log
 zig-out
 zig-pkg
━┳[navetuvojas@EndeavourLaptop]━[6:19:24]━[/home/navetuvojas/Projects/Zig/zBuilder]
 ┗━🮥 Read ./test.sh
─────┬────────────────────────────────────────────────────────────────────────────────────────────────────────────
     │ File: ./test.sh
─────┼────────────────────────────────────────────────────────────────────────────────────────────────────────────
   1 │ #!/bin/bash
   2 │ 
   3 │ zig build
─────┴────────────────────────────────────────────────────────────────────────────────────────────────────────────
━┳[navetuvojas@EndeavourLaptop]━[6:19:25]━[/home/navetuvojas/Projects/Zig/zBuilder]
 ┗━🮥 ./zBuild --help
 [zBuild]-------------------------------------------------------
  An automatic source-file-watcher and builder.
  you provide where the project is, it watches it and executes your provided script.sh
 [Flags Required]-----------------------------------------------
  --Root="abs/path/to/project/root"   | Point to the absolute path to the root of the project.
  --Script="abs/path/to/script"       | What will be executed if a change is detected.
  --Directories="x y z"               | SubSirectories in root that will be watched (relative to root).
                                      +-- space separated, for example:
                                      |   --Directories="src lib mods"
                                      |   Will scan for Root/src/ Root/lib/ Root/mods recursively
 
 [Optional]-----------------------------------------------------
  --Interval="<u32>"                  | Sets the scan interval as seconds. Default: 3s 
  -h or --help                        | Prints this help message.
━┳[navetuvojas@EndeavourLaptop]━[6:19:29]━[/home/navetuvojas/Projects/Zig/zBuilder]
 ┗━🮥 ./zBuild --Root="/home/navetuvojas/Projects/Zig/zBuilder" --Script="/home/navetuvojas/Projects/Zig/zBuilder/test.sh" --Directories="src"
watching....

press ctrl+c to exit
^C
━┳[navetuvojas@EndeavourLaptop]━[6:19:35]━[/home/navetuvojas/Projects/Zig/zBuilder]
 ┗━🮥 
```

## Building

Requires Zig 0.17.x (see your `zig version`).

``` bash
zig build           # binary at zig-out/bin/zBuild
# or
zig build -Doptimize=ReleaseSafe
zig build test      # runs the stupid tests
```

# Layout
 - `src/main.zig` combined cli + zBuild(watcher)

this exists because why not.
