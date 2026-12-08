; ============================================================================
;  Aeloxis BIOS boot stub  (kind "boot": a disk image a PC BIOS can start)
;
;  Layout of the image :   sector 0      boot sector (16-bit, ends with 55 AA)
;                          sectors 1..n  stage 2 (this file: A20, memory map, load, long mode)
;                          after that    YOUR PROGRAM (64-bit code, loaded at 1 MiB and started there)
;
;  What it does (all by the book, nothing exotic) :
;    1. BIOS loads sector 0 at 0x7C00 (DL = boot drive).  We load stage 2 with INT 13h AH=42h (LBA extensions).
;    2. stage 2: video mode 3 (80x25 text), fast A20, memory map by INT 15h E820 -> boot info block at 0x500,
;       "unreal mode" (4 GiB data segment in FS) so the program can be copied above 1 MiB, program loaded by INT 13h
;       in 28 KiB pieces and copied to 0x100000.
;    3. protected mode -> identity-mapped page tables (4 GiB, 2 MiB pages; addresses >= 3 GiB are uncached for devices)
;       -> long mode (PAE, LME, paging, SSE on) -> stack at 0x90000 -> jump to 0x100000 = the Aeloxis program.
;
;  Boot info block (read it with the in:os-free commands of in:boot):
;    0x500  dd 'AXBT'    0x504 db boot drive    0x508 dw number of memory-map entries
;    0x510  entries, 24 bytes each: base (8), length (8), type (4; 1 = usable RAM), attributes (4)   (max 40)
;
;  NOT run-tested on a real machine or an emulator (none on the build machine) - see LANGUAGE.txt.
; ============================================================================
if ~ definite BOOTSTUB_DEFINED
BOOTSTUB_DEFINED = 1
KBASE = 100000h
macro aeloxis_boot_begin
	org 7C00h
	use16
boot1:
	cli
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 7C00h
	sti
	cld
	mov [bootdrv], dl
	mov si, dap1
	mov ah, 42h
	int 13h
	jc diskfail
	jmp stage2
diskfail:
	mov si, msg_err
.p:	lodsb
	test al, al
	jz .h
	mov ah, 0Eh
	mov bx, 7
	int 10h
	jmp .p
.h:	hlt
	jmp .h
dap1:	db 10h, 0
	dw S2SECT
	dw 7E00h, 0
	dq 1
bootdrv: db 0
msg_err: db 'Aeloxis: cannot read the disk', 0
	db 510 - ($ - boot1) dup 0
	dw 0AA55h

stage2:
	mov ax, 3				; 80x25 text
	int 10h
	in al, 92h				; fast A20
	or al, 2
	and al, 0FEh
	out 92h, al
	; boot info + memory map (INT 15h E820)
	mov dword [500h], 'AXBT'
	mov al, [bootdrv]
	mov [504h], al
	xor ebx, ebx
	mov di, 510h
	xor bp, bp
.e820:
	mov eax, 0E820h
	mov edx, 534D4150h
	mov ecx, 24
	mov dword [di+20], 1
	int 15h
	jc .e820done
	cmp eax, 534D4150h
	jne .e820done
	jcxz .next
	mov eax, [di+8]
	or eax, [di+12]
	jz .next
	inc bp
	add di, 24
.next:
	test ebx, ebx
	jz .e820done
	cmp bp, 40
	jb .e820
.e820done:
	mov [508h], bp
	; unreal mode : FS gets a flat 4 GiB limit and keeps it in real mode
	cli
	lgdt [gdtr]
	mov eax, cr0
	or al, 1
	mov cr0, eax
	jmp $ + 2
	mov bx, 10h
	mov fs, bx
	and al, 0FEh
	mov cr0, eax
	jmp 0:.real
.real:
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 7C00h
	sti
	; load the program : KSECT sectors from LBA 1+S2SECT, 56 sectors at a time via 0x10000, copied to 1 MiB
	mov edi, KBASE
	mov ebp, KSECT
	mov dword [dap2 + 8], 1 + S2SECT
.chunk:
	test ebp, ebp
	jz .loaded
	mov eax, 56
	cmp ebp, eax
	jae @f
	mov eax, ebp
@@:
	mov [dap2 + 2], ax
	movzx ebx, ax
	mov si, dap2
	mov ah, 42h
	mov dl, [bootdrv]
	int 13h
	jc diskfail
	mov ecx, ebx
	shl ecx, 7
	mov esi, 10000h
.cp:
	mov eax, [fs:esi]
	mov [fs:edi], eax
	add esi, 4
	add edi, 4
	dec ecx
	jnz .cp
	add [dap2 + 8], ebx
	sub ebp, ebx
	jmp .chunk
.loaded:
	cli
	mov eax, cr0
	or eax, 1
	mov cr0, eax
	jmp 08h:pm32
dap2:	db 10h, 0
	dw 0
	dw 0, 1000h
	dq 0

	align 8
gdt:	dq 0
	dq 00CF9A000000FFFFh			; 08h  code32 flat
	dq 00CF92000000FFFFh			; 10h  data flat
	dq 00AF9A000000FFFFh			; 18h  code64
gdtr:	dw $ - gdt - 1
	dd gdt

	use32
pm32:
	mov ax, 10h
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov fs, ax
	mov gs, ax
	mov esp, 90000h
	xor eax, eax				; page tables at 0x1000 .. 0x6FFF
	mov edi, 1000h
	mov ecx, 6000h / 4
	rep stosd
	mov dword [1000h], 2000h or 3		; PML4[0] -> PDPT
	mov dword [2000h], 3000h or 3		; PDPT[0..3] -> four page directories (4 GiB)
	mov dword [2008h], 4000h or 3
	mov dword [2010h], 5000h or 3
	mov dword [2018h], 6000h or 3
	mov edi, 3000h
	mov eax, 83h				; present, writable, 2 MiB page
	mov ecx, 2048
.pd:
	mov edx, eax
	cmp eax, 0C0000000h
	jb @f
	or edx, 18h				; device space (>= 3 GiB): write-through, cache disabled
@@:
	mov [edi], edx
	mov dword [edi + 4], 0
	add eax, 200000h
	add edi, 8
	dec ecx
	jnz .pd
	mov eax, cr4
	or eax, 620h				; PAE + OSFXSR + OSXMMEXCPT (SSE for decimals)
	mov cr4, eax
	mov eax, 1000h
	mov cr3, eax
	mov ecx, 0C0000080h
	rdmsr
	or eax, 100h				; EFER.LME
	wrmsr
	mov eax, cr0
	or eax, 80000003h			; paging + MP + protected
	and eax, not 4				; EM off (SSE)
	mov cr0, eax
	jmp 18h:lm64

	use64
lm64:
	mov ax, 10h
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov fs, ax
	mov gs, ax
	mov rsp, 90000h
	mov rax, KBASE
	jmp rax
	align 512
stage2_end:
S2SECT = (stage2_end - stage2) / 512
	org KBASE
	use64
end macro
end if
