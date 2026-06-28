@echo off
rem ==========================================================================
rem  ytp_remix.bat
rem  Windows 8.1 compatible FFmpeg-only YouTube Poop style remix generator.
rem
rem  Usage:
rem      ytp_remix.bat "input.mp4" "output.mp4"
rem
rem  ffmpeg.exe and ffprobe.exe must be in the same folder as this batch file.
rem  Change SEED below to reproduce a different deterministic random remix.
rem ==========================================================================

setlocal EnableExtensions EnableDelayedExpansion

rem ----- User-editable randomness seed. Same input + same seed = same choices. -----
set "SEED=8675309"

rem ----- Validate command line arguments and local FFmpeg tools. -----
if "%~1"=="" goto :Usage
if "%~2"=="" goto :Usage
set "INPUT=%~f1"
set "OUTPUT=%~f2"
set "SCRIPT_DIR=%~dp0"
set "FFMPEG=%SCRIPT_DIR%ffmpeg.exe"
set "FFPROBE=%SCRIPT_DIR%ffprobe.exe"

if not exist "%INPUT%" (
    echo ERROR: Input file not found: "%INPUT%"
    exit /b 1
)
if not exist "%FFMPEG%" (
    echo ERROR: ffmpeg.exe must be beside this batch file: "%FFMPEG%"
    exit /b 1
)
if not exist "%FFPROBE%" (
    echo ERROR: ffprobe.exe must be beside this batch file: "%FFPROBE%"
    exit /b 1
)

rem ----- Create a private temporary workspace. The random suffix is not used for remix decisions. -----
set "WORK=%TEMP%\ytp_remix_%RANDOM%_%RANDOM%"
md "%WORK%" 2>nul
if errorlevel 1 (
    echo ERROR: Could not create temporary folder: "%WORK%"
    exit /b 1
)
set "LIST=%WORK%\concat.txt"
set "COUNT=0"
set "WRITTEN=0"

rem ----- Read duration with ffprobe. The integer seconds value keeps CMD math simple. -----
for /f "usebackq tokens=1 delims=." %%D in (`"%FFPROBE%" -v error -show_entries format^=duration -of default^=noprint_wrappers^=1:nokey^=1 "%INPUT%"`) do (
    set "DURATION=%%D"
    goto :GotDuration
)
:GotDuration
if not defined DURATION (
    echo ERROR: Could not read input duration.
    call :Cleanup
    exit /b 1
)
if !DURATION! LSS 1 set "DURATION=1"

rem ----- Pick a clip count from the duration, clamped for practical runtimes. -----
set /a CLIPS=DURATION*2+20
if !CLIPS! LSS 30 set /a CLIPS=30
if !CLIPS! GTR 220 set /a CLIPS=220

echo Input : "%INPUT%"
echo Output: "%OUTPUT%"
echo Seed  : !SEED!
echo Clips : !CLIPS!
echo Temp  : "%WORK%"
echo.

rem ----- Generate, effect, and record many randomized clips. Failures are skipped. -----
call :GenerateClips

rem ----- Concatenate surviving clips into the requested H.264/AAC MP4. -----
call :ConcatClips
set "FINAL_RC=!ERRORLEVEL!"

rem ----- Always remove temporary files before leaving. -----
call :Cleanup
exit /b !FINAL_RC!

:Usage
echo Usage: %~nx0 "input.mp4" "output.mp4"
echo.
echo Edit the SEED variable near the top of this file to reproduce or change the remix.
exit /b 1

rem ==========================================================================
rem  Subroutine: Rand
rem  Deterministic linear congruential pseudo-random number generator.
rem  Output: RND is 0..32767. Do not use CMD's %%RANDOM%% for remix choices.
rem ==========================================================================
:Rand
set /a SEED=(SEED*214013+2531011) ^& 0x7fffffff
set /a RND=(SEED/65536) ^& 32767
exit /b 0

rem ==========================================================================
rem  Subroutine: RandRange
rem  Input : %1=min, %2=max
rem  Output: RVAL in inclusive range [min,max]
rem ==========================================================================
:RandRange
set /a RMIN=%~1
set /a RMAX=%~2
if !RMAX! LSS !RMIN! set /a RMAX=RMIN
call :Rand
set /a RVAL=RMIN+(RND %% (RMAX-RMIN+1))
exit /b 0

rem ==========================================================================
rem  Subroutine: ToTime
rem  Input : %1=centiseconds integer
rem  Output: TVAL as seconds.cc, suitable for FFmpeg durations/timestamps
rem ==========================================================================
:ToTime
set /a TCS=%~1
if !TCS! LSS 0 set /a TCS=0
set /a TSEC=TCS/100
set /a TREM=TCS%%100
if !TREM! LSS 10 (set "TVAL=!TSEC!.0!TREM!") else (set "TVAL=!TSEC!.!TREM!")
exit /b 0

rem ==========================================================================
rem  Subroutine: GenerateClips
rem  Chooses random timestamps, durations, duplication, and effects.
rem ==========================================================================
:GenerateClips
type nul > "%LIST%"
set /a MAXSTART=DURATION*100-160
if !MAXSTART! LSS 0 set /a MAXSTART=0

for /l %%I in (1,1,!CLIPS!) do (
    call :RandRange 10 150
    set "LENCS=!RVAL!"
    call :RandRange 0 !MAXSTART!
    set "STARTCS=!RVAL!"
    call :RandRange 1 100
    set "DUPES=1"
    if !RVAL! LEQ 14 set "DUPES=2"
    if !RVAL! GEQ 98 set "DUPES=3"

    for /l %%D in (1,1,!DUPES!) do (
        set /a COUNT+=1
        call :BuildAndRunClip !COUNT! !STARTCS! !LENCS!
    )
)
exit /b 0

rem ==========================================================================
rem  Subroutine: BuildAndRunClip
rem  Inputs: %1=clip number, %2=start centiseconds, %3=length centiseconds
rem  Builds one FFmpeg command with matched video/audio timing, skips on failure.
rem ==========================================================================
:BuildAndRunClip
set "IDX=%~1"
set "STARTCS=%~2"
set "LENCS=%~3"
call :ToTime !STARTCS!
set "START=!TVAL!"
call :ToTime !LENCS!
set "LENGTH=!TVAL!"
set "CLIP=%WORK%\clip_!IDX!.mp4"

rem ----- Base filters normalize timestamps and formats for concatenation. -----
set "VF=setpts=PTS-STARTPTS,scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
set "AF=asetpts=PTS-STARTPTS,aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo"

rem ----- Occasionally reverse both streams. -----
call :RandRange 1 100
if !RVAL! LEQ 16 (
    set "VF=!VF!,reverse"
    set "AF=!AF!,areverse"
)

rem ----- Occasionally alter speed while keeping audio/video synchronized. -----
call :RandRange 1 100
if !RVAL! LEQ 18 (
    call :RandRange 55 85
    set "SPDNUM=!RVAL!"
    set "SPEED=0.!SPDNUM!"
    set "VF=!VF!,setpts=PTS/!SPEED!"
    set "AF=!AF!,atempo=!SPEED!"
) else if !RVAL! GEQ 83 (
    call :RandRange 120 190
    set "SPDNUM=!RVAL!"
    set "SPEED=!SPDNUM:~0,1!.!SPDNUM:~1!"
    set "VF=!VF!,setpts=PTS/!SPEED!"
    set "AF=!AF!,atempo=!SPEED!"
)

rem ----- Occasionally freeze the final frame and pad audio silence to match. -----
call :RandRange 1 100
if !RVAL! LEQ 13 (
    call :RandRange 8 45
    call :ToTime !RVAL!
    set "FREEZE=!TVAL!"
    set "VF=!VF!,tpad=stop_mode=clone:stop_duration=!FREEZE!"
    set "AF=!AF!,apad=pad_dur=!FREEZE!"
)

rem ----- Random video geometry and color/noise/detail effects. -----
call :RandRange 1 100
if !RVAL! LEQ 24 set "VF=!VF!,hflip"

call :RandRange 1 100
if !RVAL! LEQ 20 (
    call :RandRange -5 5
    set "ANGLE=!RVAL!*PI/180"
    set "VF=!VF!,rotate=!ANGLE!:fillcolor=black"
)

call :RandRange 1 100
if !RVAL! LEQ 30 (
    call :RandRange -180 180
    set "HUE=!RVAL!"
    call :RandRange 40 220
    set "SAT=!RVAL!"
    set "VF=!VF!,hue=h=!HUE!:s=!SAT!/100"
)

call :RandRange 1 100
if !RVAL! LEQ 35 (
    call :RandRange -40 40
    set "BR=!RVAL!"
    call :RandRange 60 180
    set "CT=!RVAL!"
    set "VF=!VF!,eq=brightness=!BR!/100:contrast=!CT!/100"
)

call :RandRange 1 100
if !RVAL! LEQ 18 (
    call :RandRange 8 35
    set "VF=!VF!,noise=alls=!RVAL!:allf=t+u"
)

call :RandRange 1 100
if !RVAL! LEQ 14 set "VF=!VF!,unsharp=5:5:1.2:3:3:0.5"
call :RandRange 1 100
if !RVAL! LEQ 12 set "VF=!VF!,boxblur=2:1"
call :RandRange 1 100
if !RVAL! LEQ 13 set "VF=!VF!,scale=iw/8:ih/8:flags=neighbor,scale=iw*8:ih*8:flags=neighbor"

rem ----- Random audio effects: gain, pitch, echo, clipping, filters, flanger. -----
call :RandRange 1 100
if !RVAL! LEQ 38 (
    call :RandRange 35 220
    set "AF=!AF!,volume=!RVAL!/100"
)

call :RandRange 1 100
if !RVAL! LEQ 18 (
    call :RandRange 75 135
    set "PITCH=!RVAL!"
    set /a INV=10000/PITCH
    set /a INVWHOLE=INV/100
    set /a INVFRAC=INV%%100
    if !INVFRAC! LSS 10 (set "INVATEMPO=!INVWHOLE!.0!INVFRAC!") else (set "INVATEMPO=!INVWHOLE!.!INVFRAC!")
    set "AF=!AF!,asetrate=44100*!PITCH!/100,aresample=44100,atempo=!INVATEMPO!"
)

call :RandRange 1 100
if !RVAL! LEQ 14 set "AF=!AF!,aecho=0.8:0.7:45:0.35"
call :RandRange 1 100
if !RVAL! LEQ 12 set "AF=!AF!,acrusher=level_in=1:level_out=1:bits=8:mode=log"
call :RandRange 1 100
if !RVAL! LEQ 15 set "AF=!AF!,lowpass=f=2500"
call :RandRange 1 100
if !RVAL! LEQ 15 set "AF=!AF!,highpass=f=300"
call :RandRange 1 100
if !RVAL! LEQ 10 set "AF=!AF!,flanger"

rem ----- Encode the clip. Failed clips are reported and not added to concat list. -----
"%FFMPEG%" -hide_banner -loglevel error -y -ss !START! -t !LENGTH! -i "%INPUT%" -vf "!VF!" -af "!AF!" -map 0:v:0 -map 0:a:0? -c:v libx264 -preset veryfast -crf 23 -c:a aac -b:a 160k -movflags +faststart -shortest "%CLIP%"
if exist "%CLIP%" (
    for %%S in ("%CLIP%") do if %%~zS GTR 0 (
        >> "%LIST%" echo file 'clip_!IDX!.mp4'
        set /a WRITTEN+=1
        echo Wrote clip !IDX!  start=!START!  length=!LENGTH!
        exit /b 0
    )
)
echo Skipped failed clip !IDX!  start=!START!  length=!LENGTH!
if exist "%CLIP%" del /f /q "%CLIP%" >nul 2>nul
exit /b 0

rem ==========================================================================
rem  Subroutine: ConcatClips
rem  Joins successful clip files and encodes the final playable MP4.
rem ==========================================================================
:ConcatClips
if !WRITTEN! LEQ 0 (
    echo ERROR: No clips were generated successfully.
    exit /b 1
)

echo.
echo Concatenating !WRITTEN! clips...
pushd "%WORK%"
"%FFMPEG%" -hide_banner -loglevel error -y -f concat -safe 0 -i "concat.txt" -c:v libx264 -preset veryfast -crf 22 -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart "%OUTPUT%"
set "RC=!ERRORLEVEL!"
popd
if not "!RC!"=="0" (
    echo ERROR: Final concatenation failed.
    exit /b !RC!
)
echo Done: "%OUTPUT%"
exit /b 0

rem ==========================================================================
rem  Subroutine: Cleanup
rem  Deletes all temporary clips and concat files created by this script.
rem ==========================================================================
:Cleanup
if defined WORK if exist "%WORK%" rd /s /q "%WORK%" >nul 2>nul
exit /b 0
