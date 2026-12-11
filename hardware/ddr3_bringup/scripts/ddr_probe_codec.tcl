# Tcl's scan/format %x conversions are limited to native integer width.
# These helpers keep the wide Virtual JTAG record intact with bignum arithmetic.
proc hex_to_bigint {raw} {
    set digits [string trim $raw]
    regsub {^0[xX]} $digits {} digits
    if {$digits eq "" || ![regexp {^[0-9a-fA-F]+$} $digits]} {
        error "Invalid hexadecimal probe value: $raw"
    }
    set value 0
    foreach digit_char [split $digits ""] {
        scan $digit_char %x digit
        set value [expr {($value << 4) | $digit}]
    }
    return $value
}

proc bigint_to_hex {value width} {
    set result ""
    for {set i 0} {$i < $width} {incr i} {
        set nibble [expr {$value & 15}]
        set result "[format %x $nibble]$result"
        set value [expr {$value / 16}]
    }
    return $result
}
