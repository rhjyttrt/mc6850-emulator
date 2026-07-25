#define __SFR_OFFSET 0
#include <avr/io.h>

#define r_bus_state r16    /* bus control state */
#define r_status    r17    /* status reg */
#define r_control   r18    /* control reg */
#define r_flags     r19    /* sequence flags */
#define r_rx_buf    r20    /* rx buffer */
#define r_tx_buf    r21    /* tx buffer */
#define r_scratch1  r22    /* scratch 1 */
#define r_scratch2  r23    /* scratch 2 */
#define r_bg_state  r24    /* background state */
#define r_ff        r25    /* 0xff mask */
#define r_00        r2     /* 0x00 mask */

#define SR_RDRF     0      /* rx reg full */
#define SR_TDRE     1      /* tx reg empty */
#define SR_DCD      2      /* dcd status */
#define SR_CTS      3      /* cts status */
#define SR_FE       4      /* framing error */
#define SR_OVRN     5      /* overrun error */
#define SR_PE       6      /* parity error */
#define SR_IRQ      7      /* irq status */

#define FLAG_STAT_READ      0 /* status read flag */
#define FLAG_DCD_STAT_READ  1 /* dcd read flag */
#define FLAG_DCD_PIN_LAST   2 /* last dcd pin state */

.global setup
.section .text

setup:
    cli                     ; disable interrupts

    clr     r_00            ; clear r2
    ldi     r_scratch1, 0xFF
    mov     r_ff, r_scratch1 ; set r25 to 0xff
    clr     r_bg_state

    ldi     r_scratch1, hi8(RAMEND)
    out     SPH, r_scratch1 ; init stack high
    ldi     r_scratch1, lo8(RAMEND)
    out     SPL, r_scratch1 ; init stack low

    out     DDRB, r_00      ; portb as input
    out     PORTB, r_00     ; disable pullups

    out     DDRA, r_00      ; porta as input
    sbi     DDRA, PA6       ; pa6 as rts output
    sbi     PORTA, PA6      ; rts high

    cbi     DDRC, PC0       ; pc0 as dcd input
    cbi     DDRC, PC1       ; pc1 as irq output
    cbi     PORTC, PC1      ; portc1 low
    cbi     DDRC, PC2       ; pc2 as reset input

    out     UBRRH, r_00
    ldi     r_scratch1, 129
    out     UBRRL, r_scratch1 ; default 9600 baud

    ldi     r_scratch1, (1<<RXEN) | (1<<TXEN)
    out     UCSRB, r_scratch1 ; enable rx and tx

    ldi     r_scratch1, (1<<URSEL) | (1<<UCSZ1) | (1<<UCSZ0)
    out     UCSRC, r_scratch1 ; 8n1 format

    clr     r_control       ; clear control reg
    rcall   master_reset

bus_loop:
    in      r_bus_state, PINA   ; sample bus control
    
    sbrc    r_bus_state, PA5
    rjmp    wait_e_low_sync     ; sync if e is high

    mov     r_scratch1, r_bus_state
    andi    r_scratch1, 0x1F    ; mask control lines

    cpi     r_scratch1, 0x13
    breq    pre_status_read     ; status read
    cpi     r_scratch1, 0x1B
    breq    pre_rx_read         ; rx read
    cpi     r_scratch1, 0x03
    breq    pre_control_write   ; control write
    cpi     r_scratch1, 0x0B
    brne    1f
    rjmp    pre_tx_write        ; tx write
1:

    rcall   service_background_slice ; background slice
    rjmp    bus_loop

wait_e_low_sync:
    sbic    PINA, PA5           ; wait for e low
    rjmp    wait_e_low_sync
    rjmp    bus_loop

pre_status_read:
    out     PORTB, r_status     ; set portb output data
wait_stat_e_high:
    sbis    PINA, PA5           ; wait for e high
    rjmp    wait_stat_e_high

    out     DDRB, r_ff          ; enable drivers

wait_stat_e_low:
    sbic    PINA, PA5           ; wait for e low
    rjmp    wait_stat_e_low

    out     DDRB, r_00          ; float bus
    out     PORTB, r_00

    sbr     r_flags, (1<<FLAG_STAT_READ)
    cbr     r_flags, (1<<FLAG_DCD_STAT_READ)
    sbrc    r_status, SR_DCD
    sbr     r_flags, (1<<FLAG_DCD_STAT_READ)
    rjmp    bus_loop

pre_rx_read:
    out     PORTB, r_rx_buf     ; set rx byte
wait_rx_e_high:
    sbis    PINA, PA5           ; wait for e high
    rjmp    wait_rx_e_high

    out     DDRB, r_ff          ; enable drivers

wait_rx_e_low:
    sbic    PINA, PA5           ; wait for e low
    rjmp    wait_rx_e_low

    out     DDRB, r_00          ; float bus
    out     PORTB, r_00

    cbr     r_status, (1<<SR_RDRF) | (1<<SR_PE) | (1<<SR_FE)
    
    sbrc    r_flags, FLAG_STAT_READ
    cbr     r_status, (1<<SR_OVRN)
    
    sbrc    r_flags, FLAG_DCD_STAT_READ
    cbr     r_status, (1<<SR_DCD)

    cbr     r_flags, (1<<FLAG_STAT_READ) | (1<<FLAG_DCD_STAT_READ)
    rcall   evaluate_irq
    rjmp    bus_loop

pre_control_write:
    cbr     r_flags, (1<<FLAG_STAT_READ)

wait_ctrl_e_high:
    sbis    PINA, PA5           ; wait for e high
    rjmp    wait_ctrl_e_high

wait_ctrl_e_low:
    in      r_tx_buf, PINB      ; read bus data
    sbic    PINA, PA5           ; wait for e low
    rjmp    wait_ctrl_e_low

    mov     r_control, r_tx_buf
    
    mov     r_scratch1, r_control
    andi    r_scratch1, 0x03
    cpi     r_scratch1, 0x03
    breq    do_sw_master_reset  ; master reset

    rcall   apply_control_register
    rcall   evaluate_irq
    rjmp    bus_loop

do_sw_master_reset:
    andi    r_control, 0xFC     ; preserve cr2-cr7
    rcall   master_reset
    rjmp    bus_loop

pre_tx_write:
    cbr     r_flags, (1<<FLAG_STAT_READ)

wait_tx_e_high:
    sbis    PINA, PA5           ; wait for e high
    rjmp    wait_tx_e_high

wait_tx_e_low:
    in      r_tx_buf, PINB      ; read bus data
    sbic    PINA, PA5           ; wait for e low
    rjmp    wait_tx_e_low

    sbrc    r_status, SR_CTS
    rjmp    bus_loop            ; ignore if cts high

    mov     r_scratch1, r_control
    andi    r_scratch1, 0x60
    cpi     r_scratch1, 0x60
    brne    1f
    rjmp    bus_loop            ; ignore if tx break
1:

    out     UDR, r_tx_buf       ; send to usart
    cbr     r_status, (1<<SR_TDRE)
    rcall   evaluate_irq
    rjmp    bus_loop

service_background_slice:
    cpi     r_bg_state, 0
    breq    slice_0_reset
    cpi     r_bg_state, 1
    breq    slice_1_cts
    cpi     r_bg_state, 2
    breq    slice_2_dcd
    cpi     r_bg_state, 3
    breq    slice_3_rx
    rjmp    slice_4_tx_irq

slice_0_reset:
    ldi     r_bg_state, 1
    sbic    PINC, PC2           ; check reset pin
    ret
    clr     r_control
    rcall   master_reset
    ret

slice_1_cts:
    ldi     r_bg_state, 2
    sbic    PINA, PA7           ; check cts pin
    rjmp    slice_cts_high

    cbr     r_status, (1<<SR_CTS) | (1<<SR_TDRE)
    in      r_scratch1, UCSRA
    sbrc    r_scratch1, UDRE
    sbr     r_status, (1<<SR_TDRE)
    ret

slice_cts_high:
    sbr     r_status, (1<<SR_CTS)
    cbr     r_status, (1<<SR_TDRE)
    ret

slice_2_dcd:
    ldi     r_bg_state, 3
    sbic    PINC, PC0           ; check dcd pin
    rjmp    slice_dcd_high

    cbr     r_status, (1<<SR_DCD)
    cbr     r_flags, (1<<FLAG_DCD_PIN_LAST)
    ret

slice_dcd_high:
    sbrc    r_flags, FLAG_DCD_PIN_LAST
    ret                         ; edge already processed

    sbr     r_status, (1<<SR_DCD)
    sbr     r_flags, (1<<FLAG_DCD_PIN_LAST)
    ret

slice_3_rx:
    ldi     r_bg_state, 4
    sbic    PINC, PC0           ; check dcd pin
    ret
    sbrc    r_status, SR_DCD
    ret

    in      r_scratch1, UCSRA
    sbrs    r_scratch1, RXC     ; check rx byte
    ret

    sbrc    r_status, SR_RDRF
    rjmp    slice_rx_overrun

    sbrc    r_scratch1, FE
    sbr     r_status, (1<<SR_FE)
    sbrc    r_scratch1, PE
    sbr     r_status, (1<<SR_PE)
    sbrc    r_scratch1, DOR
    sbr     r_status, (1<<SR_OVRN)

    in      r_rx_buf, UDR       ; read rx byte
    sbr     r_status, (1<<SR_RDRF)
    ret

slice_rx_overrun:
    sbr     r_status, (1<<SR_OVRN)
    in      r_scratch1, UDR     ; discard byte
    ret

slice_4_tx_irq:
    clr     r_bg_state
    rcall   evaluate_irq
    ret

master_reset:
    clr     r_status
    clr     r_flags

flush_fifo:
    in      r_scratch1, UCSRA
    sbrs    r_scratch1, RXC
    rjmp    fifo_empty
    in      r_scratch1, UDR
    rjmp    flush_fifo

fifo_empty:
    sbic    PINA, PA7           ; check cts pin
    rjmp    reset_cts_inactive
    sbr     r_status, (1<<SR_TDRE)
    rjmp    reset_dcd_check

reset_cts_inactive:
    sbr     r_status, (1<<SR_CTS)

reset_dcd_check:
    sbic    PINC, PC0           ; check dcd pin
    rjmp    reset_dcd_high
    cbr     r_flags, (1<<FLAG_DCD_PIN_LAST)
    rjmp    reset_finish

reset_dcd_high:
    sbr     r_status, (1<<SR_DCD)
    sbr     r_flags, (1<<FLAG_DCD_PIN_LAST)

reset_finish:
    sbi     PORTA, PA6          ; rts high
    rcall   evaluate_irq
    ret

apply_control_register:
    mov     r_scratch1, r_control
    andi    r_scratch1, 0x03

    cpi     r_scratch1, 0x00
    breq    set_div_1
    cpi     r_scratch1, 0x01
    breq    set_div_16

set_div_64:                     ; divide by 64
    cbi     UCSRA, U2X
    ldi     r_scratch2, hi8(519)
    out     UBRRH, r_scratch2
    ldi     r_scratch2, lo8(519)
    out     UBRRL, r_scratch2
    rjmp    config_rts_break

set_div_16:                     ; divide by 16
    cbi     UCSRA, U2X
    out     UBRRH, r_00
    ldi     r_scratch2, 129
    out     UBRRL, r_scratch2
    rjmp    config_rts_break

set_div_1:                      ; divide by 1
    sbi     UCSRA, U2X
    out     UBRRH, r_00
    ldi     r_scratch2, 21
    out     UBRRL, r_scratch2

config_rts_break:
    mov     r_scratch1, r_control
    andi    r_scratch1, 0x60

    cpi     r_scratch1, 0x00
    breq    rts_low_no_irq
    cpi     r_scratch1, 0x20
    breq    rts_low_irq
    cpi     r_scratch1, 0x40
    breq    rts_high

    cbi     PORTA, PA6          ; rts low
    in      r_scratch2, UCSRB
    cbr     r_scratch2, (1<<TXEN)
    out     UCSRB, r_scratch2
    sbi     DDRD, PD1
    cbi     PORTD, PD1          ; txd low
    rjmp    config_word_format

rts_low_no_irq:
rts_low_irq:
    cbi     PORTA, PA6          ; rts low
    rjmp    restore_usart_tx
rts_high:
    sbi     PORTA, PA6          ; rts high

restore_usart_tx:
    sbi     PORTD, PD1
    in      r_scratch2, UCSRB
    sbr     r_scratch2, (1<<TXEN)
    out     UCSRB, r_scratch2

config_word_format:
    mov     r_scratch1, r_control
    lsr     r_scratch1
    lsr     r_scratch1
    andi    r_scratch1, 0x07

    cpi     r_scratch1, 0x00
    breq    fmt_7e2
    cpi     r_scratch1, 0x01
    breq    fmt_7o2
    cpi     r_scratch1, 0x02
    breq    fmt_7e1
    cpi     r_scratch1, 0x03
    breq    fmt_7o1
    cpi     r_scratch1, 0x04
    breq    fmt_8n2
    cpi     r_scratch1, 0x05
    breq    fmt_8n1
    cpi     r_scratch1, 0x06
    breq    fmt_8e1

fmt_8o1:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<UPM0) | (1<<UCSZ1) | (1<<UCSZ0)
    rjmp    apply_ucsrc
fmt_7e2:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<USBS) | (1<<UCSZ1)
    rjmp    apply_ucsrc
fmt_7o2:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<UPM0) | (1<<USBS) | (1<<UCSZ1)
    rjmp    apply_ucsrc
fmt_7e1:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<UCSZ1)
    rjmp    apply_ucsrc
fmt_7o1:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<UPM0) | (1<<UCSZ1)
    rjmp    apply_ucsrc
fmt_8n2:
    ldi     r_scratch2, (1<<URSEL) | (1<<USBS) | (1<<UCSZ1) | (1<<UCSZ0)
    rjmp    apply_ucsrc
fmt_8n1:
    ldi     r_scratch2, (1<<URSEL) | (1<<UCSZ1) | (1<<UCSZ0)
    rjmp    apply_ucsrc
fmt_8e1:
    ldi     r_scratch2, (1<<URSEL) | (1<<UPM1) | (1<<UCSZ1) | (1<<UCSZ0)

apply_ucsrc:
    out     UCSRC, r_scratch2
    ret

evaluate_irq:
    clr     r_scratch1

    sbrs    r_control, 7
    rjmp    check_tx_irq

    mov     r_scratch2, r_status
    andi    r_scratch2, (1<<SR_RDRF) | (1<<SR_OVRN) | (1<<SR_DCD)
    tst     r_scratch2
    breq    check_tx_irq
    inc     r_scratch1

check_tx_irq:
    mov     r_scratch2, r_control
    andi    r_scratch2, 0x60
    cpi     r_scratch2, 0x20
    brne    check_irq_trigger
    sbrc    r_status, SR_TDRE
    inc     r_scratch1

check_irq_trigger:
    tst     r_scratch1
    breq    clear_irq_pin

assert_irq_pin:
    sbr     r_status, (1<<SR_IRQ)
    sbi     DDRC, PC1           ; drive irq low
    ret

clear_irq_pin:
    cbr     r_status, (1<<SR_IRQ)
    cbi     DDRC, PC1           ; release irq
    ret