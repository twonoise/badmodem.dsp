// 2ch:   faust2lv2 -double badmodem.dsp  &&  sed -i -e 's/out2/thru0/g' -e 's/out3/err0/g' -e 's/out4/thru1/g' -e 's/out5/err1/g' -e '/lv2:name "Baud Div"/a\\tlv2:portProperty lv2:integer ;' -e '/lv2:name "Pattern"/a\\tlv2:portProperty lv2:integer ;' badmodem.lv2/badmodem.ttl  &&  cp -R badmodem.lv2/ /usr/local/lib/lv2/

// 4ch:   faust2lv2 -double badmodem.dsp  &&  sed -i -e 's/out4/thru0/g' -e 's/out5/err0/g' -e 's/out6/thru1/g' -e 's/out7/err1/g' -e 's/out8/thru2/g' -e 's/out9/err2/g' -e 's/out10/thru3/g' -e 's/out11/err3/g' -e '/lv2:name "Baud Div"/a\\tlv2:portProperty lv2:integer ;' -e '/lv2:name "Pattern"/a\\tlv2:portProperty lv2:integer ;' badmodem.lv2/badmodem.ttl  &&  cp -R badmodem.lv2/ /usr/local/lib/lv2/

channels = 4;  /* 1...8 */

declare name "BadModem4"; // No spaces for better JACK port names.
declare version "2026";
declare author "jpka";
declare license "MIT";
declare description "Analog Audio continuity (integrity) test";

import("stdfaust.lib");


/* I. Common section */

/* RX symbol phase display will be vs. this pure TX clock. */
phase_ramp = ba.period(d);
AT(n) = @(abs(n % 65536)); /* NOTE For older Faust like 2.79.3; remove and replace AT to @ on latest */

/* II. Transmitter section */

sop_align = int : ba.latch(ba.period(1 << dMax) == 0);  /* For user controls */

/* Baud or Symbol Rate */
dMin = 2;           /* 1/4 of SR is fastest possible */
dMax = 6;
/* BUG Power cycle plugin after change! FIXME See FSR clock note NOTE */
dNum = hslider("[00] [style:knob] Baud Div", dMin + 2, dMin, dMax, 1) : sop_align;
d = (1 << dNum) <: _, (ma.SR / _ : hbargraph("[01] [style:numerical] Baud", 1, 1e6)) : attach;

/* Data source is self starting FSR, aka scrambler of constant '1', aka PRBS source.
 * Only pure tone (non adjustable) clock.
 * I have invented special type of FSR, which is:
 *  not Fibonacci nor Galois, not linear/LFSR type;
 *   thus, not subjected to U.S. patents 4,304,962 and 7,487,194;
 *  uses branched structure and feeds back;
 *  have only two XOR, include for n=8, which requires four XOR for above linear types;
 *  parametrized vs. n on range n=3...14;
 *  BUT not work (not reach max length) for n=6: length != 63;
 * Note that 1st XOR is kickstart/inverter only, so omitted with theoretical math */
z(n) = AT (n * d - 1);
nlfbsr(n) = 1 : xor ~ (z(n - 2) : xor ~ (z(1) : xor ~ z(2)));

/* Toggle flipflop for diff BPSK (DPSK?) modulator: Phase inverted on '1', stays same at '0' */
tff = != ~ z(1);

pNum = hslider("[02] [style:menu{'PRBS':0;'01010101':1;'00110011':2;'10000000':3;'PRBS plain':4;'Triangle':5}] Pattern", 0, 0, 5, 1) : sop_align;

tx_err = button("[04] Push Err") : sop_align <: _, AT(d) : xor;

prbs_len(ch) = 14 - ch % 8;
prbs(ch) = nlfbsr(prbs_len(ch));

tx_data(ch) = prbs(ch),
              (1 : != ~ z(1)),
              (1 : != ~ z(2)),
              ba.pulsen(d, d * 8)
                : ba.selectn(4, pNum % 4) : tff : xor(tx_err);

triangle(p) = abs(ba.period(p * 2) - p) / p * 2 - 1;  /* Wave for visual search */

tx(ch) = os.oscsin(ma.SR / 4) <: _, * (-1.0) : select2(tx_data(ch)),
         prbs(ch),
         triangle(d * 16) * ((ch % 2) * 2 - 1)
           : select3(max(pNum - 3, 0))
           * hslider ("[03] [style:knob] TX Level [unit:%]", 20, 10, 100, 1) / 100.0;


/* III. Receiver section */

vu_meter(x) = attach(x, abs(x) : max ~ -(0.5/ma.SR) : vbargraph("[05] RX Level [unit:V]", 0, 1));

/* Clock recovery with pulse output, centered at middle of symbol.
 * All receiver "digital" logic will be run at this clock. */
demod(in) = p, kick_flywheel, clock, data /* test points */ , clock, data
with {
  p = in : ma.zc | xor(1', 1'');                /* 1 sample width pulse, w/ startup */
  win = int(d / 32);                            /* Extra window for low bit rates   */
  kick_flywheel = xor(1) : ba.sweep(d) <: >= (d - win), <= (win) : |;
  clock = p : AT (d / 2) <: _, kick_flywheel : |   /* 1 or 2+ samples width pulse      */
        <: (_ == 1) & (_' == 0);                /* 1 sample width pulse             */
  /* Recovered phase (vs. local pure tone). Each phase change is one sample clock skew of ADC vs. DAC. This value is display only */
  phase = ba.latch(clock),
          (phase_ramp : ba.latch(clock) : vbargraph("[07] [style:numerical] Phase", 0, 1 << dMax)) : attach;
  data = in > (0.0) : phase;        /* Actually, it's  in > (0.0) : ba.latch(clock) */
};

/* Unlike of transmitter, here we operate with recovered clock. Special gated delay, or in fact just a D triggers chain in terms of HDL, need here. */
Z(pulse, n) = seq(i, n, ba.latch(pulse) : mem);

pick(l,n) = l : route(outputs(l),1, n+1, 1); /* NOTE For older Faust like 2.79.3; use ba.pick on latest */

/* Decoder, aka descrambler, uses linear structure and feed forward.
 * For our special encoder, way too large and unpredictable delays are required. */
k0(n) = pick((0, 0, 0, 0, 1, 1, 6,  8, 11,  8, 13, 28, 27, 33, 116), n);
k1(n) = pick((0, 0, 0, 0, 3, 5, 3, 15,  8, 11, 47, 11, 37, 97,  77), n);
lffsr(n, pulse, in) = pulse, /* Just thru out */
                      (in : Z(pulse, 1) <: _, (Z(pulse, k0(n)) <: _, Z(pulse, k1(n)) : xor) : xor);

pulse_countup_clr(trig, clr) = + (trig > trig') ~ _ * (clr xor (1));

clear = button("[08] Clear");
/* Non '1' received bits are errors. */
err_cnt(n, pulse, in) = in : xor(1) : & (pulse) <:
  _, (ba.on_and_off(_, clear) /*: hbargraph("[09] [style:led] ERROR", 0, 1)*/) : attach <:
  /* Our feed-forward descrambler multiplies single bit errors. We'll divide it back for eyecandy result; of course, it differs from ITU measurement methods actually used for PDH links. */
  _, (pulse_countup_clr(_, clear) / 6 : int : vbargraph("[10] [style:numerical] ERRORS", 0, 999999)) : attach;


/* I/O and interconnections section */

x = !;  /* Checkpoints: _ to enable, ! to cut */

process = hgroup("Bad Modem",

  /* Transmitter: different PRBS channels */

  par(i, channels,
    tx(i) : _
  ),

  /* Receiver: independent, different PRBS channels */

  par(i, channels,                      /*   Some test points:                      */
    _ : vu_meter                 <: _,  /* Input copy, or Thru out                  */
    (_ <: _ * AT(d) : * (-1.0)    <: x,  /* Delayed by T and multiplied with itself  */
    (fi.lowpass(7, ma.SR / d)    <: x,  /* Filtered                                 */
    (demod                        : x,  /* Zero cross pulses                        */
                                    x,  /* Flywheel pulses                          */
                                    x,  /* Recovered clock pulses                   */
                                    x,  /* Received data                            */
    (lffsr(prbs_len(i)) <:      (!, x), /* Descrambled data                         */
    (err_cnt(prbs_len(i))         : _   /* Pulse error output for oscope / recorder */
  ))))))
);
