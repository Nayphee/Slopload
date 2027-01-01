# SlopLoad 1.0-rc30 • Real C64 test kit

**Start with test 1.** You need a C64, a working Datasette, a disk drive
or equivalent on device 8, and a cassette you can record over. Wind past
the clear leader. Keep the original images and use writable copies.
Reset between programs. With a switchable KERNAL, select the stock
KERNAL for tape loading. Leave turbo and the REU off for the first run.

The separate `slopload-realtest-1.0-rc30.zip` contains these files. Check
`VERSION` and, on a PC, `sha256sum -c SHA256SUMS` in the unpacked folder.

| Image | What to use it for |
|---|---|
| `slopload-test.d64` | 1541 starter disk. SLOPLOAD64, TAPWRITER, SID-SLM, three self-checking programs, Crossy, Flappy, SLOPLOAD.SID and two prepared tunes. Nearly full (some 15 blocks free). Write TAP files to a larger disk. |
| `slopload-test.d81` | 1581 starter disk. All ten tools, the test programs, demos, CROSSY14K.TAP and SIDE.TAP. Use this instead of the D64 if you have a 1581. |
| `extra-test.d81` | All ten tools and ALIGN-DEMO.TAP, LEVELS.TAP and SCREENON.TAP. |
| `battleroyale.d81` | Optional game tests 7 and 8. Includes BATTLEROYALE, BATTLEROYALE.TAP, LOADING.KOA and tools. |
| `slopload64-tools.d64`, `slopload64-assets.d64`, `slopload64-docs.d64` | The release disks. Load NOTES from the docs disk for the manual. |
| `slopload64.d81` | All three release disks together. |

The TAP files are also supplied separately for a tape interface.
`battleroyale-crossy.tap` is BATTLEROYALE.TAP on the game disk.
The game disk and its TAP are included when the game and picture are
available to the kit builder.

## First recording

### 1. Crossy-Load with music, one block at a time

Mount the starter disk in drive 8.

    LOAD"SLOPLOAD64",8
    RUN

Look for **SLOPLOAD 1.0-RC30** and check the machine type. Press a menu
number, answer its questions with RETURN, then press a key when asked
to return to the menu. At a file prompt, `$` lists the directory.

| Key | Answer |
|---|---|
| 1 • Program | Drive 8, TEST14K |
| 3 • Module | Drive 8, CROSSY-LOAD.LM. Choose ending 2 to wait for SPACE, then 1 for percent. |
| 5 • Music | Drive 8, SLOPLOAD.SLM. Choose 1 to start music before the module. |
| 6 • Speed | 0 |
| 9 • Output | 1 for cassette. If asked to write in one go, answer N. |

Press RETURN at the menu, then RECORD and PLAY when prompted. Expect
motor stops as the C64 reads more from disk. Once the menu returns,
stop the deck, rewind to the start of the recording and reset the C64.
Type `LOAD`, press RETURN and press PLAY. Try the joystick in port 2.
When loading finishes, press SPACE. Look for **PASS with a green border**.
A red FAIL means the program ran but its data checksum failed. A tape
error before the program starts is a different result. Record the
block or symptom before retrying. If the loader requests a retry, rewind
a little and press PLAY. Record whether it recovers.

### 1a. Prepare the tune on the C64

Load `SID-SLM` from a fresh writable starter disk and RUN. Choose 1,
drive 8, SLOPLOAD.SID. At the menu press RETURN. Let the 3,000 play calls
finish, save as TUNE.SLM, then return to the menu and press Q.
Repeat test 1 with TUNE.SLM on line 5. Compare the sound and the result.

### 2. Continuous recording with an REU

Enable at least 512 KB of REU memory. Repeat test 1, checking the
reported memory size. On line 7 select 6 for fire. On line 9 choose
cassette and answer Y to writing in one go. Listen for uninterrupted
motor operation during writing. Check the border colours and PASS.

### 3. Large program

Start fresh. Choose TEST63K on line 1, leave both modules and music
empty, choose cassette on line 9 and write block by block. This tests
RAM under the ROMs and I/O. The program should start automatically and
show PASS.

## TAP files and tools

### 4. Create a TAP and write it back

Use a fresh copy of slopload-test.d81. Set program TEST14K, module
FLAPPY-LOAD.LM on line 3, music ENIGMA.SLM on line 5, and output 2 on
line 9. Accept the defaults and write TEST14K.TAP to drive 8. If the
drive lacks space, use a blank disk in another drive for the output.

For this and the remaining prebuilt TAPs, use a tape interface or
**TAPWRITER with an REU of at least 512 KB**.

    LOAD"TAPWRITER",8
    RUN

Enter the TAP drive and filename. Wait for the size and duration.
Press RECORD and PLAY only when prompted. At DONE, stop, rewind, reset
and load the recording. Expect Flappy-Load followed by PASS.

### 5. PC master

Write CROSSY14K.TAP from the starter D81. Expect Crossy-Load with
Enigma Street. Press SPACE after loading and check PASS.

### 6. Two programs on one side

Write SIDE.TAP. Load TEST6K and check PASS. Stop the deck, reset without
rewinding and LOAD again. TEST14K should also show PASS.

### 7. Battle Royale

Write BATTLEROYALE.TAP from the game disk. Expect Crossy-Load with music,
then the game's title after SPACE. Compare with a recording made on the
C64 using test 1 and BATTLEROYALE on line 1. Check traffic, logs, trains,
collisions and any flicker while loading.

### 8. Picture and music

On the writable game disk, run PICTURE-LM. Select LOADING.KOA on line 1.
Press S to preview and RETURN at the menu to save LOADING.LM. Run
SLOPLOAD64 with BATTLEROYALE, LOADING.LM on line 3 and ENIGMA.SLM on
line 5. Write to cassette. Expect the picture and music, then the title.

### 9. Accelerators

Repeat test 1 on a C128 in C64 mode or an Ultimate with U64 Turbo
Registers enabled. Record the reported machine and the pauses between
blocks. On a SuperCPU try only the TAP creation part of test 4.

### 10. DECK-CHECK

Use the tools disk or a starter D81. Run DECK-CHECK with a separate
writable cassette. Select 1 to write, rewind, then 2 to read. Record
how many of 19 sets it reads, speed, wow, flutter and both recommended
speeds. Press 1 on the results screen to list the sets. Repeat the read
three times. Try test 1 at the recommended module speed on line 6.

Use 4 with test 1's recording to check the blocks and the end of tape.
Use 3 to watch a commercial tape's leader and data. A tape made and
read on the same deck cannot establish compatibility with other decks.

### 11. Alignment display

Write ALIGN-DEMO.TAP from extra-test.d81. Load it and watch the four
peaks, MARGIN and BEST during the 30-second signal. Leave the head
adjustment alone. After the signal the machine should automatically
LOAD again, show Chute-Load and start TEST14K. Check PASS.

### 12. Countdown

Repeat test 1, choosing 3 for the number by the loading bar. Expect
an extra read during mastering. Compare the countdown to 0:00 with a
watch and record any drift.

### 13. Capture a cassette

Run TAPREADER with an REU and a blank output disk. Press PLAY on test
1's rewound cassette, then STOP on the deck at the end. Record the
duration and save as RUN1.TAP. Try writing that file to another cassette
with TAPWRITER and loading it. Keep the capture for diagnosis.

### 14. Stop and restart between levels

Write LEVELS.TAP from extra-test.d81. Leave PLAY down throughout loading.
Watch for 1, 2, 3 at the top left. Each number precedes a pause of about
three seconds and a motor restart. The program checks all 1,024 bytes of
each file at $4000, $6000 and $8000. Expect green PASS after the third
file. If it stalls, record the last number and whether the motor ran.

### 15. Screen on

Write SCREENON.TAP from extra-test.d81. After the initial KERNAL load,
watch for black inside the border, stripes confined to the border, then
Flappy-Load and TEST14K. Record flashes, any stripes across the middle,
a red border before the module, or a failure to reach PASS.

## Results to keep

Copy this line for each attempt, including failed attempts.

    Test __  PAL/NTSC __  Machine __  KERNAL __  Drive __  REU __
    Deck __  Cassette __  Speed __  Write time __  Load time __
    PASS / FAIL / RETRY __  Last block or message __  Notes __

For test 10 keep both results screens from each read. For test 11 note
the margin and whether four peaks stayed distinct. For test 13 keep
RUN1.TAP. From the unpacked PC release, run
`python3 tools/seamcheck.py RUN1.TAP` to inspect the motor stops.
