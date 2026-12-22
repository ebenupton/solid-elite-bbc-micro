\ ******************************************************************************
\
\ elite-resident.asm - the loader's resident block A, main RAM &0400-&07FF
\
\ Port (docs/memory-map.md): the original's loader put the recursive text
\ tokens (WORDS: QQ18, then SNE and ACT) at &0400-&07FF. The port puts QQ18 in
\ each program's cold bank, and this block in its place: the code that must
\ be visible whatever is paged at &8000-&BFFF, because it pages the banks
\ itself or because the MOS enters it with any ROM paged in:
\
\   * the far calls between a program's home and cold banks, and the bank
\     numbers that the loader found (elite-far.asm);
\
\   * PCLI, the game's OSCLI, which loads the programs and the blueprint
\     files into sideways RAM;
\
\   * WRCHR and BRKR, the WRCHV and BRKV handlers, which page the program's
\     home bank in and go on through its S% table, as the original's vectors
\     went through S% at &11E3;
\
\ then, at &07C0, the sine table SNE, as in the original, and at &07E0, where
\ its arctan table ACT was (nothing reads it), the flight code's table UNIV
\ (elite-text-tokens.asm's blocks tagged resident).
\
\ ******************************************************************************

 INCLUDE "1-source-files/main-sources/elite-far.asm"

\ ******************************************************************************
\
\       Name: PCLI
\       Type: Subroutine
\   Category: Loader
\    Summary: The game's OSCLI: load a program or a blueprint file into
\             sideways RAM, or pass a command to the MOS
\
\ ------------------------------------------------------------------------------
\
\ Port: both programs call OSCLI through here (OSCLI = PCLI in their
\ sources). The original's commands that load the programs ("L.T.CODE",
\ "R.T.CODE", "R.D.CODE") and the ship blueprints ("L.D.MOx") now load the
\ port's images instead, which DFS cannot load into sideways RAM itself (it
\ is paged in at &8000 while it loads): each is loaded into main RAM at
\ STAGE% and copied into its bank:
\
\   * "L.x.CODE" loads program x's home image (x.CODEH) into the home bank
\     and its cold image (x.CODEC) into the cold bank, and returns to the
\     caller's address, now in the new program's home bank (the flight
\     code's INBAY, which loads the docked code after a death, returns into
\     the docked code's INBAY, as in the original);
\
\   * "R.x.CODE" does the same and then runs the program at S%, as *RUN
\     did;
\
\   * "L.D.MOx" loads blueprint file D.MOx into the home bank's blueprint
\     slot, BPSLOT%.
\
\ Any other command (*CAT, *DELETE, *DIR) goes to the MOS. The command is
\ copied into main RAM first in every case, as the filing system reads it
\ with its own ROM paged in at &8000.
\
\ ------------------------------------------------------------------------------
\
\ Arguments:
\
\   (Y X)               The command, terminated by a carriage return, in main
\                       RAM or in the caller's bank
\
\ ******************************************************************************

.PCLI

 STX pcs+1              \ Set the address in the LDA below to the command
 STY pcs+2

 LDA &F4                \ Note the caller's bank
 STA pbank

 LDA #&FF               \ Tell the frame layer that the screen buffers have
 STA GSTASH             \ been used (the staging area and DFS's workspace are
                        \ in buffer 0), so that its next frame blanks both

 JSR dfsin              \ Put DFS's workspace back at &1000-&10FF, where the
                        \ renderer's second screen buffer may have drawn over
                        \ it since the last disc command (dfsin, below)

 LDX #0                 \ Copy the command into pcbuf, up to and including its
                        \ carriage return
.pcl1

.pcs

 LDA &FFFF,X            \ (the address is set above)
 STA pcbuf,X
 INX
 CMP #13
 BNE pcl1

 LDA pcbuf+1            \ A load or run of a file in a directory is "L.d.name"
 CMP #'.'               \ or "R.d.name": anything else goes to the MOS
 BNE pmos
 LDA pcbuf+3
 CMP #'.'
 BNE pmos

 LDA pcbuf+4            \ "x.CODE" is a program, "D.MOx" a blueprint file
 CMP #'C'
 BEQ pprog
 CMP #'M'
 BEQ pbp

.pmos

 LDX #LO(pcbuf)         \ Pass the command to the MOS's OSCLI, from main RAM
 LDY #HI(pcbuf)         \ (which pages the caller's bank back in from &F4 when
 JSR &FFF7              \ it has finished)

 JMP dfsout             \ Keep DFS's workspace (and return; a command that
                        \ fails ends at BRKV instead, leaving the last copy)

.pbp

 JSR pload              \ Load the blueprint file to STAGE%

 LDA BANK4              \ Copy it to the home bank's blueprint slot (its pages,
 LDX #HI(BPSLOT_END% - BPSLOT% + &FF)   \ up to the quarter squares)
 LDY #HI(BPSLOT%)
 JSR bcopy

 ASSERT BPSLOT% + (BPSLOT_END% - BPSLOT% + &FF) DIV 256 * 256 = QSL

 JMP prest              \ Page the caller's bank back in and return

.pprog

 LDX #FG_DIRECT         \ The new program starts on the screen as the docked code
 JSR GCALL              \ draws it: the renderer in direct mode, buffer 1 on
                        \ show

 LDA #'H'               \ Load x.CODEH, the program's home image, to STAGE%
 STA pcbuf+8
 LDA #13
 STA pcbuf+9
 JSR pload

 LDA BANK4              \ Copy it into the home bank, up to the quarter squares,
 LDX #HI(QSL - HOME%)   \ which the loader made and no image holds
 LDY #HI(HOME%)
 JSR bcopy

 LDA STAGE%+14          \ Copy the program's main RAM part, PROGM% to
 STA pcm1+1             \ PROGM_END%, from its image in the home image, which
 LDA STAGE%+15          \ S%+14 gives as staged (its address in bank 4, less
 STA pcm1+2             \ HOME%, plus STAGE%: the home image is still there):
 LDA #HI(PROGM%)        \ its whole pages, then the rest
 STA pcm2+2
 LDY #HI(PROGM_END% - PROGM%)
 LDX #0

.pcm1

 LDA &FFFF,X            \ (the addresses are set above, and moved on a page at
                        \ a time)
.pcm2

 STA LO(PROGM%) + &FF00,X
 INX
 BNE pcm3
 INC pcm1+2             \ (a page done: the next one)
 INC pcm2+2
 DEY                    \ (Y >= 0 after: this BPL is effectively a JMP)
 BPL pcm1
 ASSERT HI(PROGM_END% - PROGM%) < &80

.pcm3

 TYA                    \ On the part's last page (Y = 0), stop at its end
 BNE pcm1
 CPX #LO(PROGM_END% - PROGM%)
 BNE pcm1

 ASSERT LO(PROGM_END% - PROGM%) <> 0

 LDA #'C'               \ Load x.CODEC, the program's cold image, to STAGE%
 STA pcbuf+8
 JSR pload

 LDA BANK7              \ Copy it into the cold bank
 LDX #64
 LDY #&80
 JSR bcopy

 LDA pcbuf              \ If this is "L.", return to the caller (in the bank
 CMP #'R'               \ that was paged, which now holds the new program)
 BNE prest

 JSR dfsout             \ Otherwise keep DFS's workspace and run the program at
 LDA BANK4              \ S% in its home bank
 JSR pgin
 JMP HOME%

.prest

 JSR dfsout             \ Keep DFS's workspace

 LDA pbank              \ Page the caller's bank back in and return
 JMP pgin

\ ******************************************************************************
\
\       Name: bcopy
\       Type: Subroutine
\   Category: Loader
\    Summary: Copy pages from STAGE% into a sideways RAM bank
\
\ ------------------------------------------------------------------------------
\
\ Arguments:
\
\   A                   The bank (ROMSEL)
\
\   X                   The number of pages to copy
\
\   Y                   The page in the bank to copy to
\
\ ******************************************************************************

.bcopy

 STY bc2+2              \ Set the destination page in the STA below

 LDY #HI(STAGE%)        \ Set the source page in the LDA below
 STY bc1+2

 JSR pgin               \ Page the bank in

 LDY #0

.bc1

 LDA &FF00,Y            \ (the source page is set above)

.bc2

 STA &FF00,Y            \ (the destination page is set above)

 INY
 BNE bc1
 INC bc1+2
 INC bc2+2
 DEX
 BNE bc1

 RTS

\ ******************************************************************************
\
\       Name: dfsin
\       Type: Subroutine
\   Category: Loader
\    Summary: Put DFS's workspace back before a disc command, and keep it
\             after one (dfsout)
\
\ ------------------------------------------------------------------------------
\
\ Port: the renderer's second screen buffer (BUF0, &1000-&3FFF) covers
\ DFS's static workspace at &1000-&10FF, so PCLI keeps that page in bank 5
\ between disc commands, in the last 64 bytes of four of the row runs' pages
\ (DFSTAIL%, a quarter in each: nothing else is there, and no program's load
\ touches the bank): dfsin copies it back before each command, and dfsout
\ copies it out after. Until the first dfsout (dfsok = 0), DFS's workspace
\ has not been taken, and dfsin leaves it. Both leave the caller's bank
\ paged in. The copy's loop is one for both ways: the instruction on the
\ bank's byte (dfsb) between two on the page's byte (dfsa, dfsc), a load
\ and two stores (the first of a stale A, which the second puts right) or
\ a store and two loads.
\
\ ******************************************************************************

.dfsin

 JSR rdin               \ Stop the rupture's clock switches while the disc is in
                        \ use (DFS's NMIs could fall inside one: rdin)

 LDA dfsok              \ If DFS's workspace has not been kept yet, leave it
 BEQ dfs3

 LDA #&BD               \ Copy DFSTAIL% to &1000: LDA DFSTAIL%,X and STA
 LDX #&99               \ &1000,Y
 BNE dfs1               \ (this BNE is effectively a JMP)

.dfsout

 JSR rdout              \ Start the rupture's clock switches again (rdout)

 LDA #&FF               \ Note that DFS's workspace is kept
 STA dfsok

 LDA #&9D               \ Copy &1000 to DFSTAIL%: STA DFSTAIL%,X and LDA
 LDX #&B9               \ &1000,Y

.dfs1

 STA dfsb               \ Set the instructions' opcodes, and the first
 STX dfsa               \ quarter's page
 STX dfsc
 LDA #HI(DFSTAIL%)
 STA dfsb+2

 LDA &F4                \ Page bank 5 in, keeping the paged bank on the stack
 PHA
 LDA BANK5
 JSR pgin

 LDX #LO(DFSTAIL%)      \ X is the byte in the run's page, Y the byte in
 LDY #0                 \ DFS's page

.dfs2

.dfsa

 LDA &1000,Y            \ (the opcodes are set above)

.dfsb

 STA DFSTAIL% AND &FF00,X   \ (and the page)

.dfsc

 LDA &1000,Y

 INX                    \ After a run's page's last byte, the next run's
 BNE dfs4
 LDX #LO(DFSTAIL%)
 INC dfsb+2

.dfs4

 INY
 BNE dfs2

 PLA                    \ Page the bank back in (pgin) and return

.pgin

 STA &F4                \ Page bank A in
 STA VIA+&30

.dfs3

 RTS

.dfsok

 EQUB 0                 \ Non-zero once DFS's workspace has been kept

\ ******************************************************************************
\
\       Name: pload
\       Type: Subroutine
\   Category: Loader
\    Summary: Load the file named at pcbuf+2 to STAGE%
\
\ ******************************************************************************

.pload

 LDX #6                 \ Set up the OSFILE block (the filing system writes the
.pld1                   \ file's details into it, so it is set each time)
 LDA pblk0,X
 STA pblk,X
 DEX
 BPL pld1

 LDA #&FF               \ Call OSFILE with A = &FF to load the file to the
 LDX #LO(pblk)          \ address in the block, STAGE%
 LDY #HI(pblk)
 JMP &FFDD

.pblk0

 EQUW pcbuf+2           \ The file name
 EQUD STAGE%            \ The load address
 EQUB 0                 \ 0: load to the address in the block

\ ******************************************************************************
\
\       Name: WRCHR
\       Type: Subroutine
\   Category: Text
\    Summary: The WRCHV handler: print a character through the program's S%
\
\ ------------------------------------------------------------------------------
\
\ Port: WRCHV points here, and the MOS may call it with any ROM paged in (as
\ when DFS prints a catalogue). It pages the program's home bank in, calls
\ S%+6 (JMP TT26 in the flight code, JMP CHPR in the docked code), where the
\ original's WRCHV pointed, and pages the caller's ROM back in.
\
\ ******************************************************************************

.WRCHR

 PHA                    \ Store the character on the stack

 LDA &F4                \ Store the caller's ROM on the stack
 PHA

 LDA BANK4              \ Page the program's home bank in
 JSR pgin

 TSX                    \ Fetch the character from the stack
 LDA &102,X

 JSR HOME%+6            \ Print it through S%+6

 PLA                    \ Page the caller's ROM back in
 JSR pgin

 PLA                    \ Restore the character into A and return
 RTS

\ ******************************************************************************
\
\       Name: BRKR
\       Type: Subroutine
\   Category: Utility routines
\    Summary: The BRKV handler: go on to the program's handler through its S%
\
\ ------------------------------------------------------------------------------
\
\ Port: BRKV points here, and the MOS enters it with its language ROM paged
\ in. It pages the program's home bank in and jumps to S%+11, where the
\ original's BRKV pointed: JMP BRBR1, or (in the docked code, which changes
\ that JMP's address, BRKV = S%+12) JMP BRBR or JMP MEBRK.
\
\ ******************************************************************************

.BRKR

 JSR rdout              \ Start the rupture's clock switches again, in case a
                        \ disc command ended here with an error

 LDA BANK4              \ Page the program's home bank in
 JSR pgin

 JMP HOME%+11           \ Go on to the program's handler

\ ******************************************************************************
\
\       Name: S1%
\       Type: Variable
\   Category: Save and load
\    Summary: The drive and directory number used when saving or loading a
\             commander file
\  Deep dive: Commander save files
\
\ ------------------------------------------------------------------------------
\
\ The drive part of this string (the "0") is updated with the chosen drive in
\ the GTNMEW routine, but the directory part (the "E") is fixed. The variable
\ is followed directly by the commander file at NA%, which starts with the
\ commander name, so the full string at S1% is in the format ":0.E.JAMESON",
\ which gives the full filename of the commander file.
\
\ ******************************************************************************

.S1%

 EQUS ":0.E."

\ ******************************************************************************
\
\       Name: NA%
\       Type: Variable
\   Category: Save and load
\    Summary: The data block for the last saved commander
\  Deep dive: Commander save files
\             The competition code
\
\ ------------------------------------------------------------------------------
\
\ Contains the last saved commander data, with the name at NA% and the data at
\ NA%+8 onwards. The size of the data block is given in NT% (which also includes
\ the two checksum bytes that follow this block). This block is initially set up
\ with the default commander, which can be maxed out for testing purposes by
\ setting Q% to TRUE.
\
\ The commander's name is stored at NA%, and can be up to 7 characters long
\ (the DFS filename limit). It is terminated with a carriage return character,
\ ASCII 13.
\
\ The offset of each byte within a saved commander file is also shown as #0, #1
\ and so on, so the kill tally, for example, is in bytes #71 and #72 of the
\ saved file. The related variable name from the current commander block is
\ also shown.
\
\ ******************************************************************************

.NA%

 EQUS "JAMESON"         \ The current commander name, which defaults to JAMESON
 EQUB 13                \
                        \ The commander name can be up to seven characters (the
                        \ DFS limit for filenames), and is terminated by a
                        \ carriage return

                        \ NA%+8 is the start of the commander data block
                        \
                        \ This block contains the last saved commander data
                        \ block. As the game is played it uses an identical
                        \ block at location TP to store the current commander
                        \ state, and that block is copied here when the game is
                        \ saved. Conversely, when the game starts up, the block
                        \ here is copied to TP, which restores the last saved
                        \ commander when we die
                        \
                        \ The initial state of this block defines the default
                        \ commander. Q% can be set to TRUE to give the default
                        \ commander lots of credits and equipment

 EQUB 0                 \ TP = Mission status, #0

 EQUB 20                \ QQ0 = Current system X-coordinate (Lave), #1
 EQUB 173               \ QQ1 = Current system Y-coordinate (Lave), #2

 EQUW &5A4A             \ QQ21 = Seed s0 for system 0, galaxy 0 (Tibedied), #3-4
 EQUW &0248             \ QQ21 = Seed s1 for system 0, galaxy 0 (Tibedied), #5-6
 EQUW &B753             \ QQ21 = Seed s2 for system 0, galaxy 0 (Tibedied), #7-8

IF Q%
 EQUD &00CA9A3B         \ CASH = Amount of cash (100,000,000 Cr), #9-12
ELSE
 EQUD &E8030000         \ CASH = Amount of cash (100 Cr), #9-12
ENDIF

 EQUB 70                \ QQ14 = Fuel level, #13

 EQUB 0                 \ COK = Competition flags, #14

 EQUB 0                 \ GCNT = Galaxy number, 0-7, #15

 EQUB POW+(128 AND Q%)  \ LASER = Front laser, #16

 EQUB (POW+128) AND Q%  \ LASER+1 = Rear laser, #17

 EQUB 0                 \ LASER+2 = Left laser, #18

 EQUB 0                 \ LASER+3 = Right laser, #19

 EQUW 0                 \ These bytes appear to be unused (they were originally
                        \ used for up/down lasers, but they were dropped),
                        \ #20-21

 EQUB 22 + (15 AND Q%)  \ CRGO = Cargo capacity, #22

 EQUB 0                 \ QQ20+0  = Amount of food in cargo hold, #23
 EQUB 0                 \ QQ20+1  = Amount of textiles in cargo hold, #24
 EQUB 0                 \ QQ20+2  = Amount of radioactives in cargo hold, #25
 EQUB 0                 \ QQ20+3  = Amount of slaves in cargo hold, #26
 EQUB 0                 \ QQ20+4  = Amount of liquor/Wines in cargo hold, #27
 EQUB 0                 \ QQ20+5  = Amount of luxuries in cargo hold, #28
 EQUB 0                 \ QQ20+6  = Amount of narcotics in cargo hold, #29
 EQUB 0                 \ QQ20+7  = Amount of computers in cargo hold, #30
 EQUB 0                 \ QQ20+8  = Amount of machinery in cargo hold, #31
 EQUB 0                 \ QQ20+9  = Amount of alloys in cargo hold, #32
 EQUB 0                 \ QQ20+10 = Amount of firearms in cargo hold, #33
 EQUB 0                 \ QQ20+11 = Amount of furs in cargo hold, #34
 EQUB 0                 \ QQ20+12 = Amount of minerals in cargo hold, #35
 EQUB 0                 \ QQ20+13 = Amount of gold in cargo hold, #36
 EQUB 0                 \ QQ20+14 = Amount of platinum in cargo hold, #37
 EQUB 0                 \ QQ20+15 = Amount of gem-stones in cargo hold, #38
 EQUB 0                 \ QQ20+16 = Amount of alien items in cargo hold, #39

 EQUB Q%                \ ECM = E.C.M. system, #40

 EQUB Q%                \ BST = Fuel scoops ("barrel status"), #41

 EQUB Q% AND 127        \ BOMB = Energy bomb, #42

 EQUB Q% AND 1          \ ENGY = Energy/shield level, #43

 EQUB Q%                \ DKCMP = Docking computer, #44

 EQUB Q%                \ GHYP = Galactic hyperdrive, #45

 EQUB Q%                \ ESCP = Escape pod, #46

 EQUD 0                 \ These four bytes appear to be unused, #47-50

 EQUB 3 + (Q% AND 1)    \ NOMSL = Number of missiles, #51

 EQUB 0                 \ FIST = Legal status ("fugitive/innocent status"), #52

 EQUB 16                \ AVL+0  = Market availability of food, #53
 EQUB 15                \ AVL+1  = Market availability of textiles, #54
 EQUB 17                \ AVL+2  = Market availability of radioactives, #55
 EQUB 0                 \ AVL+3  = Market availability of slaves, #56
 EQUB 3                 \ AVL+4  = Market availability of liquor/Wines, #57
 EQUB 28                \ AVL+5  = Market availability of luxuries, #58
 EQUB 14                \ AVL+6  = Market availability of narcotics, #59
 EQUB 0                 \ AVL+7  = Market availability of computers, #60
 EQUB 0                 \ AVL+8  = Market availability of machinery, #61
 EQUB 10                \ AVL+9  = Market availability of alloys, #62
 EQUB 0                 \ AVL+10 = Market availability of firearms, #63
 EQUB 17                \ AVL+11 = Market availability of furs, #64
 EQUB 58                \ AVL+12 = Market availability of minerals, #65
 EQUB 7                 \ AVL+13 = Market availability of gold, #66
 EQUB 9                 \ AVL+14 = Market availability of platinum, #67
 EQUB 8                 \ AVL+15 = Market availability of gem-stones, #68
 EQUB 0                 \ AVL+16 = Market availability of alien items, #69

 EQUB 0                 \ QQ26 = Random byte that changes for each visit to a
                        \ system, for randomising market prices, #70

 EQUW 0                 \ TALLY = Number of kills, #71-72

 EQUB 128               \ SVC = Save count, #73

\ ******************************************************************************
\
\       Name: CHK2
\       Type: Variable
\   Category: Save and load
\    Summary: Second checksum byte for the saved commander data file
\  Deep dive: Commander save files
\             The competition code
\
\ ------------------------------------------------------------------------------
\
\ Second commander checksum byte. If the default commander is changed, a new
\ checksum will be calculated and inserted by the elite-checksum.py script.
\
\ The offset of this byte within a saved commander file is also shown (it's at
\ byte #74).
\
\ ******************************************************************************

.CHK2

 EQUB &03 EOR &A9       \ The checksum value for the default commander, EOR'd
                        \ with &A9 to make it harder to tamper with the checksum
                        \ byte, #74

\ ******************************************************************************
\
\       Name: CHK
\       Type: Variable
\   Category: Save and load
\    Summary: First checksum byte for the saved commander data file
\  Deep dive: Commander save files
\             The competition code
\
\ ------------------------------------------------------------------------------
\
\ Commander checksum byte. If the default commander is changed, a new checksum
\ will be calculated and inserted by the elite-checksum.py script.
\
\ The offset of this byte within a saved commander file is also shown (it's at
\ byte #75).
\
\ ******************************************************************************

.CHK

 EQUB &03               \ The checksum value for the default commander, #75

\ ******************************************************************************
\
\       Name: BRBR1
\       Type: Subroutine
\   Category: Loader
\    Summary: Loader break handler: print a newline and the error message, and
\             then hang the computer
\  Deep dive: Swapping between the docked and flight code
\
\ ------------------------------------------------------------------------------
\
\ This break handler is used during loading and during flight, and is resident
\ in memory throughout the game's lifecycle. The docked code loads its own
\ break handler and overrides this one until the flight code is run.
\
\ The main difference between the two handlers is that this one display the
\ error and then hangs, while the docked code displays the error and returns.
\ This is because the docked code has to cope gracefully with errors from the
\ disc access menu (such as "File not found"), which we obviously don't want to
\ terminate the game.
\
\ ******************************************************************************

.BRBR1

                        \ The following loop prints out the null-terminated
                        \ message pointed to by (&FD &FE), which is the MOS
                        \ error message pointer - so this prints the error
                        \ message on the next line

 LDY #0                 \ Set Y = 0 to act as a character counter

 LDA #13                \ Set A = 13 so the first character printed is a
                        \ carriage return

.BRBRLOOP

 JSR OSWRCH             \ Print the character in A (which contains a carriage
                        \ return on the first loop iteration), and then any
                        \ characters we fetch from the error message

 INY                    \ Increment the loop counter

 LDA (&FD),Y            \ Fetch the Y-th byte of the block pointed to by
                        \ (&FD &FE), so that's the Y-th character of the message
                        \ pointed to by the MOS error message pointer

 BNE BRBRLOOP           \ If the fetched character is non-zero, loop back to the
                        \ JSR OSWRCH above to print the it, and keep looping
                        \ until we fetch a zero (which marks the end of the
                        \ message)

 BEQ P%                 \ Hang the computer as something has gone wrong

\ ******************************************************************************
\
\       Name: IRQG
\       Type: Subroutine
\   Category: Drawing the screen
\    Summary: The game's interrupt handler: the vertical sync
\
\ ------------------------------------------------------------------------------
\
\ Port: the field is two CRTC frames, the screen (lines 0-191, MODE 1 at the
\ 2 MHz clock) and the original's mode 5 dashboard (lines 192-311, at the
\ 1 MHz clock), switched in mid-line on an exact cycle (the rupture,
\ elite-rupture.asm, docs/video-timing.md). The system VIA's timer 1 fires
\ two lines before each switch: that goes to RUPT, which makes the switch and
\ then passes the interrupt on to the MOS (its 100 Hz clock). The vertical
\ sync, in frame B, is handled as LINSCN did, without the mode: it sets DL for
\ WSCAN, writes the screen's palette (which the energy bomb's flash changes
\ for a frame) and decrements LASCT. Every other interrupt goes to the MOS's
\ handler. The loader's LOAD routine installs it.
\
\ ******************************************************************************

.IRQG

 BIT VIA+&4D            \ If timer 1 has fired (bit 6, V), this is one of the
 BVS irqt               \ rupture's two points: set up the 6845 for the next
                        \ CRTC frame at irqt

 LDA #%00000010         \ If this is not the vertical sync (CA1), pass it to the
 BIT VIA+&4D            \ MOS, through IRQMOS (the original's handler kept the
 BNE irqv               \ MOS's vector in VEC, at &7FFE, which the docked code
                        \ overwrites: the original only rarely needed it) ...

 LDA #%10111111         \ ... with timer 1 hidden from it, in the MOS's mask
 STA &0279              \ for the system VIA's interrupts (OSBYTE 233's), so
 JMP (IRQMOS)           \ that if the timer fires before the MOS reads the
                        \ flags (the ADC's end of conversion can come just
                        \ before the rupture's point), the MOS does not take
                        \ it for its clock and clear it: it stays pending,
                        \ and comes back here as the rupture's when the MOS
                        \ returns

.irqv

 TYA                    \ Store Y on the stack
 PHA

 LDA #30                \ Set the line scan counter to a non-zero value, as
 STA DL                 \ LINSCN did, so WSCAN can wait for it to change

 LDY #15                \ Write the palette, PALCMYK's sixteen bytes

.irqp

 LDA PALCMYK,Y
 STA VIA+&21
 DEY
 BPL irqp

 LDA LASCT              \ Decrement the value of LASCT, but if we go too far
 BEQ P%+5               \ and it becomes negative, bump it back up again (this
                        \ controls the pulsing of pulse lasers)

.LASDEC

 DEC LASCT

 PLA                    \ Restore Y from the stack
 TAY

 LDA VIA+&41            \ Read the System VIA's IRA to clear the CA1 interrupt

 LDA &FC                \ Restore A from the MOS's save register and return
 RTI                    \ (the vertical sync is not passed to the MOS, as in
                        \ the original, so the MOS never rewrites the ULA)

.irqt

 LDA #&FF               \ The rupture's two points: the MOS may see timer 1
 STA &0279              \ again (it is its clock), and switch the 6845's clock
 JMP RUPT               \ and set up the next CRTC frame (RUPT,
                        \ elite-rupture.asm, which passes the interrupt on to
                        \ the MOS after it)

.PANR

 EQUB 7                 \ The dashboard rows to show in frame B: 7, or 0 to hide
                        \ the dashboard (DET1)


.IRQMOS

 EQUW 0                 \ The MOS's IRQ1V handler, which IRQG passes interrupts
                        \ on to (the loader's LOAD routine sets it from VEC)

.pbank

 EQUB 0                 \ PCLI: the caller's bank

pblk = PBLK             \ PCLI: the OSFILE block (elite-map.asm)

pcbuf = PCBUF           \ PCLI: the command (elite-map.asm)

\ ******************************************************************************
\
\ The sine table SNE at &07C0, as in the original, and the flight code's UNIV
\ at &07E0, where the original's arctan table ACT was (elite-text-tokens.asm's
\ blocks tagged resident)
\
\ ******************************************************************************

 PRINT "Resident block A: &0400-", ~P%-1, ", free ", PFVA%-P%, " (then the circle engine's variables, the renderer's glue, SNE and UNIV)"
 ASSERT P% <= PFVA% AND PROGM_END% > PROGM%

\ ******************************************************************************
\
\ Port: the renderer's glue (gfx-glue.asm): GCALL, which the game calls bank
\ 6's entries through, and the trampolines that bank 6 calls bank 5 through,
\ at GLUE% (which bank 6 is built against, 2-build-files/bank6.py), then the
\ circle engine's table that both bank 4 and bank 6 read (gfx-merid.asm's
\ main pass)
\
\ ******************************************************************************

 ORG GLUE%

 INCLUDE "1-source-files/main-sources/gfx-rws.asm"
 INCLUDE "3-assembled-output/gfx-glue-main.asm"
 INCLUDE "3-assembled-output/gfx-merid-main.asm"   \ (pcb_o, which bank 4's pc_circ
                                                   \ and bank 6's PC_ROWS read)

 PRINT "The renderer's glue: ", ~GLUE%, "-", ~P%-1, ", free ", &07C0-P%
 ASSERT P% <= &07C0

 ORG &07C0

 INCLUDE "3-assembled-output/elite-tokens-resident.asm"

 ASSERT SNE = &07C0 AND UNIV = &07E0 AND P% = &0800
