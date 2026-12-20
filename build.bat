@echo off
setlocal

if not exist target mkdir target

rem Regenerate the About build number (target\buildstamp.asm) from the clock.
powershell -NoProfile -ExecutionPolicy Bypass -File genbuild.ps1
if errorlevel 1 exit /b 1

if exist target\*.d81 del /q target\*.d81
if exist target\*.lst del /q target\*.lst
if exist target\*.lbl del /q target\*.lbl
if exist target\plus4 del /q target\plus4
if exist target\uifont del /q target\uifont
if exist target\autoboot del /q target\autoboot
if exist target\ovr-about del /q target\ovr-about
if exist target\ovr-fill del /q target\ovr-fill
if exist target\ovr-file del /q target\ovr-file
if exist target\ovr-flood del /q target\ovr-flood
if exist target\ovr-quit del /q target\ovr-quit
if exist target\ovr-flip del /q target\ovr-flip
if exist target\ovr-notimpl del /q target\ovr-notimpl
if exist target\ovr-spacing del /q target\ovr-spacing
if exist target\ovr-symmetry del /q target\ovr-symmetry
if exist target\ovr-text del /q target\ovr-text
if exist target\ovr-shape del /q target\ovr-shape
if exist target\ovr-spare del /q target\ovr-spare
if exist target\ovr-iff del /q target\ovr-iff
if exist target\ovr-palette del /q target\ovr-palette
if exist target\ovr-grid del /q target\ovr-grid
if exist target\ovr-curve del /q target\ovr-curve
if exist target\ovr-menu del /q target\ovr-menu
if exist target\ovr-mag del /q target\ovr-mag
if exist target\ovr-range del /q target\ovr-range

if not exist 64tass.exe (
    echo 64tass.exe not found in repo root.
    exit /b 1
)

64tass.exe --cbm-prg -a src\assets\uifont.asm -l target\uifont.lbl -L target\uifont.lst -o target\uifont
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\main.asm -l target\main.lbl -L target\main.lst -o target\deluxepaint65
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-about.asm -l target\ovr-about.lbl -L target\ovr-about.lst -o target\ovr-about
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-fill.asm -l target\ovr-fill.lbl -L target\ovr-fill.lst -o target\ovr-fill
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-file.asm -l target\ovr-file.lbl -L target\ovr-file.lst -o target\ovr-file
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-flood.asm -l target\ovr-flood.lbl -L target\ovr-flood.lst -o target\ovr-flood
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-quit.asm -l target\ovr-quit.lbl -L target\ovr-quit.lst -o target\ovr-quit
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-flip.asm -l target\ovr-flip.lbl -L target\ovr-flip.lst -o target\ovr-flip
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-notimpl.asm -l target\ovr-notimpl.lbl -L target\ovr-notimpl.lst -o target\ovr-notimpl
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-spacing.asm -l target\ovr-spacing.lbl -L target\ovr-spacing.lst -o target\ovr-spacing
64tass.exe --cbm-prg -a src\overlays\ovr-symmetry.asm -l target\ovr-symmetry.lbl -L target\ovr-symmetry.lst -o target\ovr-symmetry
64tass.exe --cbm-prg -a src\overlays\ovr-text.asm -l target\ovr-text.lbl -L target\ovr-text.lst -o target\ovr-text
64tass.exe --cbm-prg -a src\overlays\ovr-shape.asm -l target\ovr-shape.lbl -L target\ovr-shape.lst -o target\ovr-shape
if errorlevel 1 exit /b 1
64tass.exe --cbm-prg -a src\overlays\ovr-spare.asm -l target\ovr-spare.lbl -L target\ovr-spare.lst -o target\ovr-spare
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-menu.asm -l target\ovr-menu.lbl -L target\ovr-menu.lst -o target\ovr-menu
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-mag.asm -l target\ovr-mag.lbl -L target\ovr-mag.lst -o target\ovr-mag
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-range.asm -l target\ovr-range.lbl -L target\ovr-range.lst -o target\ovr-range
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-iff.asm -l target\ovr-iff.lbl -L target\ovr-iff.lst -o target\ovr-iff
if errorlevel 1 exit /b 1

64tass.exe --cbm-prg -a src\overlays\ovr-palette.asm -l target\ovr-palette.lbl -L target\ovr-palette.lst -o target\ovr-palette
if errorlevel 1 exit /b 1
64tass.exe --cbm-prg -a src\overlays\ovr-grid.asm -l target\ovr-grid.lbl -L target\ovr-grid.lst -o target\ovr-grid
if errorlevel 1 exit /b 1
64tass.exe --cbm-prg -a src\overlays\ovr-curve.asm -l target\ovr-curve.lbl -L target\ovr-curve.lst -o target\ovr-curve
if errorlevel 1 exit /b 1

rem AUTOBOOT.C65 (10 RUN "DELUXEPAINT65") is the disk's first file: a real MEGA65 runs it
rem at power-on and Xemu -autoload runs the first file, so both start the program.
python tools\autoboot.py deluxepaint65 target\autoboot
if errorlevel 1 exit /b 1

pushd target || exit /b 1
if not exist deluxepaint65.d81 (
    c1541.exe -format "deluxepaint65,01" d81 deluxepaint65.d81
    if errorlevel 1 (
        popd
        exit /b 1
    )
)

c1541.exe -attach deluxepaint65.d81 -write autoboot autoboot.c65 -write deluxepaint65 deluxepaint65 -write uifont uifont -write ovr-about ovr-about -write ovr-fill ovr-fill -write ovr-file ovr-file -write ovr-flood ovr-flood -write ovr-quit ovr-quit -write ovr-flip ovr-flip -write ovr-notimpl ovr-notimpl -write ovr-spacing ovr-spacing -write ovr-menu ovr-menu -write ovr-mag ovr-mag -write ovr-range ovr-range -write ovr-symmetry ovr-symmetry -write ovr-text ovr-text -write ovr-shape ovr-shape -write ovr-spare ovr-spare -write ovr-iff ovr-iff -write ovr-palette ovr-palette -write ovr-grid ovr-grid -write ovr-curve ovr-curve -write ..\src\earth.iff earth.iff -write ..\src\tut.iff tut.iff
if errorlevel 1 (
    popd
    exit /b 1
)

rem Clean up: keep only the disk, plus main.lbl/main.lst for the emulator monitor and
rem debugging (--labels). Every other file (PRGs, overlay listings, buildstamp) is an
rem intermediate of this build and is regenerated next time.
for %%f in (*) do (
    if /i not "%%f"=="deluxepaint65.d81" if /i not "%%f"=="main.lbl" if /i not "%%f"=="main.lst" del /q "%%f"
)
for /d %%d in (*) do rd /s /q "%%d"

popd
exit /b 0
