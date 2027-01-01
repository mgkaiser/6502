"""Build optional BASIC boot image; requires cc65 and an upstream checkout."""
from pathlib import Path
import subprocess, sys, re, os, json
from datetime import datetime, timezone
from build_rom import assemble
ROOT = Path(__file__).resolve().parent
up = Path(sys.argv[1]).resolve()
out = ROOT / "basic_build"
out.mkdir(exist_ok=True)
def run(*args, cwd=ROOT):
    subprocess.run(args, cwd=cwd, check=True)
# Adapt OSI configuration, retaining the upstream source and attribution.
p = up / "defines_osi.s"
s = p.read_text().replace("WIDTH\t\t\t:= 72","WIDTH\t\t\t:= 32").replace("WIDTH2\t\t\t:= 56","WIDTH2\t\t\t:= 18")
p.write_text(s)
p = up / "init.s"
s = p.read_text()
# Skip the legacy memory-size question and RAM probe entirely.
# Keep the original initialization labels and downstream setup.
def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("Unexpected upstream BASIC startup source: " + old)
    return source.replace(old, new, 1)
# Replace the whole OSI question block rather than inserting instructions
# before a short branch (which would exceed the 6502 relative offset).
memory_prompt = """        lda     #<QT_MEMORY_SIZE
        ldy     #>QT_MEMORY_SIZE
        jsr     STROUT
  .ifdef APPLE
        jsr     INLINX
  .else
        jsr     NXIN
  .endif
        stx     TXTPTR
        sty     TXTPTR+1
        jsr     CHRGET
  .ifndef AIM65
    .ifndef SYM1
        cmp     #$41
        beq     PR_WRITTEN_BY
    .endif
  .endif
        tay
        bne     L40EE
"""
s = replace_once(s, memory_prompt, """        lda     #$00
        sta     LINNUM
        lda     #$BB
        sta     LINNUM+1
        jmp     L40FA
""")
s = replace_once(s, "L4106:\n", "L4106:\n        lda     #32\n        sta     Z17\n        lda     #18\n        sta     Z18\n        jmp     L4136\n")
# CI builds retain the run number; local builds use a short development label.
# Update the fallback when adopting a newer published BASIC firmware baseline.
# MGK_CI_BASELINE allows an explicit override for offline/local builds.
build_time = datetime.now(timezone.utc)
ci_run = os.environ.get("GITHUB_RUN_NUMBER")
if ci_run:
    attempt = os.environ.get("GITHUB_RUN_ATTEMPT", "1")
    build_id = "1." + ci_run + ("." + attempt if attempt != "1" else "")
else:
    baseline = os.environ.get("MGK_CI_BASELINE", "274")
    if not re.fullmatch(r"[0-9]+", baseline):
        raise ValueError("MGK_CI_BASELINE must be a numeric CI run number")
    build_id = "1." + baseline + "-DEV"
banner = "MGK BASIC VERSION " + build_id
assert len(banner) <= 32 and re.fullmatch(r"[0-9.]+(?:-DEV)?", build_id)
print(banner, flush=True)
(out/"version.txt").write_text(banner + "\n")
git_sha = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT,
                         capture_output=True, text=True)
git_dirty = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT,
                           capture_output=True, text=True)
(out/"version_metadata.json").write_text(json.dumps({
    "version": build_id,
    "built_at_utc": build_time.isoformat(),
    "git_commit": os.environ.get("GITHUB_SHA") or (git_sha.stdout.strip() if git_sha.returncode == 0 else None),
    "git_dirty": bool(git_dirty.stdout.strip()) if git_dirty.returncode == 0 else None,
    "ci_run_number": ci_run,
}, indent=2) + "\n")
# Keep each line within the 32-column console and retain upstream credit.
splash = ["**** MGK-1 PERSONAL COMPUTER ***", "", banner.center(32).rstrip(), "65C02 / 256K VIDEO RAM".center(32).rstrip(), ""]
assert all(len(line) <= 32 for line in splash)
# QT_BYTES_FREE falls through into QT_BASIC without a NUL on OSI.
# Keep the complete contiguous STROUT string in the same ROM segment.
s = replace_once(s, "QT_BYTES_FREE:\n", '.pushseg\n.segment "MGKEXT"\nQT_BYTES_FREE:\n')
s = replace_once(s, 'OSI 6502 BASIC VERSION 1.0 REV 3.2', '",13,"'.join(splash))
s = replace_once(s, 'COPYRIGHT 1977 BY MICROSOFT CO.', 'COPYRIGHT 1977 MICROSOFT CO.')
# OSI normally prints QT_BYTES_FREE and falls through to QT_BASIC.
# Terminate the first string and explicitly print the banner before LINPRT.
s = replace_once(s, '        .byte   CR,LF,CR,LF\n  .endif\nQT_BASIC:', '        .byte   CR,LF,CR,LF,0\n  .endif\nQT_BASIC:')
s = replace_once(s, '.else\n        jsr     CRDO\n.endif\n        lda     MEMSIZ', '.else\n        jsr     CRDO\n        lda     #<QT_BASIC\n        ldy     #>QT_BASIC\n        jsr     STROUT\n        jsr     CRDO\n.endif\n        lda     MEMSIZ')
s += '\n.popseg\n'
p.write_text(s)
# Enter native STOP with carry and zero set, preserving the caller stack.
p = up / "osi_iscntc.s"
p.write_text(""".segment "CODE"
ISCNTC:
        jsr MONISCNTC
        bcc @return
        lda #0
        sec
        jmp STOP
@return:
        rts
""")

# Expand keyword scanning to a 16-bit pointer (INDEX is scratch in both
# tokenizer and LIST; LIST's line pointer is LOWTR).
p = up / "program.s"
s = p.read_text()
s = replace_once(s, "L248C:\n", "L248C:\n        lda #<TOKEN_NAME_TABLE\n        sta INDEX\n        lda #>TOKEN_NAME_TABLE\n        sta INDEX+1\n")
s = replace_once(s, "L2496:\n        iny\n", "L2496:\n        iny\n        bne L2497\n        inc INDEX+1\n")
# Initial Y is FF; initial entry falls through L2496, so compensate.
s = replace_once(s, "        stx     TXTPTR\n        dex\nL2496:", "        stx     TXTPTR\n        dex\n        dec INDEX+1\nL2496:")
s = replace_once(s, "        sbc     TOKEN_NAME_TABLE,y", "        sbc     (INDEX),y")
s = replace_once(s, "L24DB:\n        iny\n        lda     MATHTBL+28+1,y", "L24DB:\n        iny\n        bne :+\n        inc INDEX+1\n:\n        ; previous byte, including across a page boundary\n        dey\n        cpy #$ff\n        bne :+\n        dec INDEX+1\n:\n        lda (INDEX),y\n        php\n        iny\n        bne :+\n        inc INDEX+1\n:\n        plp")
s = replace_once(s, "        lda     TOKEN_NAME_TABLE,y\n        bne     L2498", "        lda     (INDEX),y\n        bne     L2498")
s = replace_once(s, "        sty     FORPNT\n        ldy     #$FF\nL25F2:", "        sty     FORPNT\n        lda #<TOKEN_NAME_TABLE\n        sta INDEX\n        lda #(>TOKEN_NAME_TABLE)-1\n        sta INDEX+1\n        ldy #$FF\nL25F2:")
for label in ("L25F5", "L25FD"):
    s = replace_once(s, label+":\n        iny\n        lda     TOKEN_NAME_TABLE,y", label+":\n        iny\n        bne :+\n        inc INDEX+1\n:\n        lda (INDEX),y")
p.write_text(s)

# Console owns physical wrapping. Synchronize BASIC's logical column after
# every character, including direct KERNAL output and cursor positioning.
p = up / "print.s"
s = p.read_text()
s = replace_once(s, "OUTDO:\n", "OUTDO:\n        pha\n        lda $0200\n        sta POSX\n        pla\n")
s = replace_once(s, "        jsr     MONCOUT\n", "        jsr     MONCOUT\n        pha\n        lda $0200\n        sta POSX\n        pla\n")
# Do not generate a second CR at the width boundary; console defers wrap.
s = replace_once(s, "        jsr     CRDO\n  .endif\nL2A4C:", "        nop\n        nop\n        nop\n  .endif\nL2A4C:")
p.write_text(s)

p = up / "token.s"
s = p.read_text()
s = replace_once(s, "\t\tcount_tokens", """        keyword_rts "CLS", MGK_CLS
        keyword_rts "COLOR", MGK_COLOR
        keyword_rts "LOCATE", MGK_LOCATE
        keyword_rts "VPOKE", MGK_VPOKE
        keyword_rts "DEMO", MGK_DEMO
        keyword_rts "CATALOG", MGK_CATALOG
        keyword_rts "DELETE", MGK_DELETE
        keyword_rts "MKDIR", MGK_MKDIR
        keyword_rts "CHDIR", MGK_CHDIR
        keyword_rts "RMDIR", MGK_RMDIR
        count_tokens""")
s = replace_once(s, '\t\tkeyword_addr "LEN", LEN', '        keyword_addr "VPEEK", MGK_VPEEK\n\t\tkeyword_addr "LEN", LEN')
s = replace_once(s, 'keyword_rts "LOAD", LOAD', 'keyword_rts "LOAD", MGK_LOAD')
s = replace_once(s, 'keyword_rts "SAVE", SAVE', 'keyword_rts "SAVE", MGK_SAVE')
s = replace_once(s, '        .segment "KEYWORDS"\n\t\t.byte   0', '        keyword "GET$", TOKEN_MGK_GET\n        keyword "BPEEK", TOKEN_MGK_BPEEK\n        keyword "BPOKE", TOKEN_MGK_BPOKE\n        keyword "MODE", TOKEN_MGK_MODE\n        keyword "PLOT", TOKEN_MGK_PLOT\n        keyword "LINE", TOKEN_MGK_LINE\n        keyword "SCROLL", TOKEN_MGK_SCROLL\n        keyword "BLIT", TOKEN_MGK_BLIT\n        keyword "SPRMOVE", TOKEN_MGK_SPRMOVE\n        keyword "SPRANIM", TOKEN_MGK_SPRANIM\n        keyword "SPRSTOP", TOKEN_MGK_SPRSTOP\n        keyword "SPRBUSY", TOKEN_MGK_SPRBUSY\n        keyword "SPRITE", TOKEN_MGK_SPRITE\n        keyword "REUSAVE", TOKEN_MGK_REUSAVE\n        keyword "REULOAD", TOKEN_MGK_REULOAD\n        keyword "REUVSAVE", TOKEN_MGK_REUVSAVE\n        keyword "REUVLOAD", TOKEN_MGK_REUVLOAD\n        keyword "REUFILL", TOKEN_MGK_REUFILL\n        keyword "REUWAIT", TOKEN_MGK_REUWAIT\n        keyword "REUBUSY", TOKEN_MGK_REUBUSY\n        keyword "REUSTATUS", TOKEN_MGK_REUSTATUS\n        keyword "REUSIZE", TOKEN_MGK_REUSIZE\n        keyword "BLOAD", TOKEN_MGK_BLOAD\n        keyword "BSAVE", TOKEN_MGK_BSAVE\n        keyword "BRUN", TOKEN_MGK_BRUN\n        keyword "AFFSRC", TOKEN_MGK_AFFSRC\n        keyword "AFFDST", TOKEN_MGK_AFFDST\n        keyword "AFFMAT", TOKEN_MGK_AFFMAT\n        keyword "AFFBLIT", TOKEN_MGK_AFFBLIT\n        .segment "KEYWORDS"\n\t\t.byte   0')
p.write_text(s)
p = up / "eval.s"
s = p.read_text()
# OSI BASIC inherits the original page-boundary return-address bug in
# FRM_STACK2. Always use the upstream CONFIG_2B carry-aware variant,
# without changing the rest of the OSI configuration.
s = replace_once(s, """.ifndef CONFIG_2B
        inc     INDEX ; bug: assumes not on page boundary
; bug exists on AppleSoft II
.endif
        pla
        sta     INDEX+1
.ifdef CONFIG_2B
        inc     INDEX
        bne     LEB69
        inc     INDEX+1
LEB69:
.endif""", """        pla
        sta     INDEX+1
        inc     INDEX
        bne     LEB69
        inc     INDEX+1
LEB69:""")
s = replace_once(s, "L2D7B:\n", "L2D7B:\n        cmp #TOKEN_MGK_GET\n        bne :+\n        jmp MGK_GET\n:\n        cmp #TOKEN_MGK_SPRBUSY\n        bne :+\n        jmp MGK_SPRBUSY\n:\n        cmp #TOKEN_MGK_REUBUSY\n        bne :+\n        jmp MGK_REUBUSY\n:\n        cmp #TOKEN_MGK_REUSTATUS\n        bne :+\n        jmp MGK_REUSTATUS\n:\n        cmp #TOKEN_MGK_REUSIZE\n        bne :+\n        jmp MGK_REUSIZE\n:\n        cmp #TOKEN_MGK_BPEEK\n        bne :+\n        jmp MGK_BPEEK\n:\n")
# Extension dispatch increases the distance to these evaluator targets.
s = replace_once(s, "        bcs     FRM_VARIABLE\n", "        bcc :+\n        jmp FRM_VARIABLE\n:\n")
s = replace_once(s, "        beq     MIN\n", "        bne :+\n        jmp MIN\n:\n")
p.write_text(s)
# OSI's legacy substring trampoline increments only the low byte of
# the saved JSR return address. Firmware layout can put that address
# at xxFF (LEFT$ currently fails while RIGHT$/MID$ work).
p = up / "string.s"
s = p.read_text()
s = replace_once(s, "        inc     JMPADRS+1\n        jmp     (JMPADRS+1)", """        inc     JMPADRS+1
        bne     :+
        inc     JMPADRS+2
:
        jmp     (JMPADRS+1)""")
p.write_text(s)
p = up / "flow1.s"
s = p.read_text()
s = replace_once(s, "EXECUTE_STATEMENT1:\n", "EXECUTE_STATEMENT1:\n        jmp MGK_DISPATCH\nMGK_LEGACY_STATEMENT:\n        sec\n")
s = replace_once(s, "        beq     RET1\n", "        jeq     RET1\n")
p.write_text(s)
(up/"mgk_extensions.s").write_text((ROOT/"firmware/basic/extensions.s").read_text())
p = up / "msbasic.s"
p.write_text(p.read_text()+"\n.include \"mgk_extensions.s\"\n.export COLD_START\n.export TOKEN_NAME_TABLE\n")
p = up / "osi.cfg"
cfg = p.read_text().replace("start = $A000, size = $3F00","start = $C003, size = $1FFD")
cfg = cfg.replace("MEMORY {", 'MEMORY {\n EXTROM: start=$F100, size=$0ED0, fill=no, file="basic_build/extensions.bin";')
cfg = re.sub(r"(KEYWORDS:\s*load\s*=\s*)BASROM", r"\g<1>EXTROM", cfg)
cfg = cfg.replace("SEGMENTS {", 'SEGMENTS {\n MGKEXT: load=EXTROM, type=ro;')
cfg = cfg.replace('file="basic_build/extensions.bin"', 'file="'+str(out/"extensions.bin")+'"')
(out/"basic.cfg").write_text(cfg)
run("ca65","-D","osi","msbasic.s","-o",str(out/"basic.o"),cwd=up)
run("ld65","-C",str(out/"basic.cfg"),str(out/"basic.o"),"-o",str(out/"basic.bin"),"-Ln",str(out/"basic.lbl"),cwd=up)
run("ca65","-I",str(ROOT/"firmware"),str(ROOT/"firmware/console.s"),"-o",str(out/"console.o"))
run("ld65","-C",str(ROOT/"firmware/console.cfg"),str(out/"console.o"),"-o",str(out/"console.bin"),"-Ln",str(out/"console.lbl"))
def symbol(file,name):
    for line in file.read_text().splitlines():
        fields=line.split()
        if len(fields)==3 and fields[2].lstrip(".")==name:
            return int(fields[1],16)
    raise ValueError("missing symbol "+name)
def jump(addr):
    return bytes([0x4c,addr&255,addr>>8])
source=(ROOT/"program.asm").read_text()
# Assemble showcase in RAM, preserving symbolic references.
source=re.split(r'(?im)^\s*\.org\s+\$fff8', source)[0]
source=re.sub(r'(?im)(\.org\s+\$)([0-9a-f]+)',lambda m:m[1]+format(int(m[2],16)-0x4000,'04x'),source)
showcase=assemble(source,base=0x4000)
image=bytearray([0xea]*32768)
image[0x1800:0x2000]=showcase[0x3800:0x4000]
run("ca65",str(ROOT/"firmware/diagnostics.s"),"-o",str(out/"diagnostics.o"))
run("ld65","-C",str(ROOT/"firmware/diagnostics.cfg"),str(out/"diagnostics.o"),"-o",str(out/"diagnostics.bin"))
diagnostics=(out/"diagnostics.bin").read_bytes()
assert len(diagnostics)==0x6000
ext=(out/"extensions.bin").read_bytes()
assert len(ext)<=0xed0
image[0x7100:0x7100+len(ext)]=ext
image[0x7ff9]=0x40
image[0x7ffe:0x8000]=bytes([0xf9,0xff])
image[0x6000:0x7000]=(out/"console.bin").read_bytes()
for addr,name in [(0xffd0,"cls"),(0xffd3,"color"),(0xffd6,"locate"),(0xffd9,"demo"),(0xffdc,"bankcall"),(0xffdf,"banktest"),(0xffe2,"catalog"),(0xffe5,"file_save_fixed"),(0xffe8,"file_load_fixed"),(0xffeb,"rdkey"),(0xffee,"cout"),(0xfff1,"stopcheck"),(0xfff4,"disk_fixed")]:
    image[addr-0x8000:addr-0x8000+3]=jump(symbol(out/"console.lbl",name))
for addr,name in [(0xf000,"bpeek"),(0xf003,"bpoke")]:
    image[addr-0x8000:addr-0x8000+3]=jump(symbol(out/"console.lbl",name))
for addr,name in [(0xf006,"sprite_arm"),(0xf009,"irq_install"),(0xf00c,"irq_enable_source"),(0xf00f,"irq_disable_source"),(0xf012,"dma_start"),(0xf015,"dma_status"),(0xf018,"dma_wait"),(0xf01b,"dma_size"),(0xf01e,"gdc_start"),(0xf021,"gdc_wait"),(0xf024,"gdc_status"),(0xf027,"gdc_submit"),(0xf02a,"math_exec"),(0xf02d,"math_trig"),(0xf030,"geo_rotate"),(0xf033,"geo_project3"),(0xf036,"geo_matrix"),(0xf039,"geo_transform"),(0xf03c,"geo_dot"),(0xf03f,"geo_cross"),(0xf042,"geo_bulk"),(0xf045,"geo_clip")]:
    image[addr-0x8000:addr-0x8000+3]=jump(symbol(out/"console.lbl",name))
image[0x7ffa:0x7ffc]=symbol(out/"console.lbl","sprite_nmi").to_bytes(2,"little")
image[0x7ffe:0x8000]=symbol(out/"console.lbl","irq_dispatch").to_bytes(2,"little")
boot=symbol(out/"console.lbl","boot")
image[0x7ffc:0x7ffe]=boot.to_bytes(2,"little")
# Verify actual assembled keyword bytes, not just source order.
raw = (out/"basic.bin").read_bytes()
offset = symbol(out/"basic.lbl","TOKEN_NAME_TABLE") - 0xF100
actual = []
word = ""
for b in ext[offset:]:
    if b == 0:
        break
    word += chr(b & 127)
    if b & 128:
        actual.append(word)
        word = ""
expected = [line.split(" ",1)[1] for line in (ROOT/"firmware/basic/tokens.lock").read_text().splitlines()]
if actual != expected:
    raise ValueError("BASIC token ABI mismatch: " + repr(actual))
bank=jump(symbol(out/"basic.lbl","COLD_START"))+(out/"basic.bin").read_bytes()
assert len(bank)<=8192
bank = bank.ljust(8192, bytes([0xea]))
for n in range(2,15):
    if 3 <= n <= 5:
        bank += diagnostics[(n-3)*8192:(n-2)*8192]
        continue
    run("ca65","-I",str(ROOT/"firmware"),"-D",f"BANK_ID={n}",str(ROOT/("firmware/sd.s" if n == 2 else "firmware/expansion.s")),"-o",str(out/f"bank{n}.o"))
    run("ld65","-C",str(ROOT/"firmware/expansion.cfg"),str(out/f"bank{n}.o"),"-o",str(out/f"bank{n}.bin"))
    bank += (out/f"bank{n}.bin").read_bytes()
assert len(bank)==114688
image=image[:8192]+image[24576:]
(out/'ROM_MAP.md').write_text("# ROM allocation\n\nBASIC bank: "+str(len(raw)+3)+" bytes\nFixed BASIC extensions: "+str(len(ext))+" bytes\nBanks 3-5: RAM-loaded diagnostics\n")
(out/"rom.hex").write_text("".join(f"{b:02X}\n" for b in image))
(out/"rom_init.vh").write_text("".join(f"    rom[14'h{i:04X}] = 8'h{b:02X};\n" for i,b in enumerate(image) if b!=0xea))
(out/"rom_banks_init.vh").write_text("".join(f"    extra_rom[17'h{i:05X}] = 8'h{b:02X};\n" for i,b in enumerate(bank) if b!=0xea))
