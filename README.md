# badmodem.dsp

<img src="img/badmodem.png" />

badmodem.dsp is analog audio continuity (integrity) test using Linux, sound card, LV2, Faust, and JACK
------------

Test goals
==========
* Should be continuous, long running and without gaps.
* Should work with non coherent clocks (with frequency drift) between transmitter and receiver.
* Should tell when clocks are coherent.
* Should allow multiple receivers per one transmitter, to decide where errors are occurs.
* Should work in one direction, without feed back line, and with receiver(s) physically distant from transmitter.
* Should expose most transmission errors like bursts, clicks, lost samples and blocks, slips, gaps, garbage (incl. channels mix), wrong incoming channel, reflections.

RTT (round trip time, or latency, or delay) change means data loss by definition, so passed test means also constant RTT.

Note that this list does not include SNR; so, low energy error like one somewhat wrong sample or weak reflection, may be not detected.

Test applicable area
====================
* Low latency digital audio workstation with multiple DACs and/or ADCs, which are subjected to audio loss due to modern design techniques of commercially available components such as motherboards and soundcards, which are today not targeted for guaranteed audio continuity any more.
* PSTN land lines, which are subjected today to have inserts of packetized transmission, often of poor quality like GSM inserts.
* Analog magnetic tape surface test (partially applicable).

Existing tools
==============
There are no tests for JACK, which are mostly meets with our goals, I see so far.

Some success can be obtained using softmodems, if we encode timestamp to data flow:
* Various ham radio, amateur packet radio, SDR modems;
* DJ index vinyl cut modem, when timestamp is _only_ encoded data.

They are packetized, not continuous, and can't be easily reworked to such mode. Using 56k softmodem, used for PSTNs recently, would be better, as it allows for continuous mode; but no such code published, and can't be easily created.

Which is worse, these modems are of very low data transmission rate: example is timecoded vinyl track, with one timestamp per ~1.5 s, which makes some transmission errors leave unattended.

Which is even worse, is all these modems, as well as, just any _modem_ by its definition, are tries to be best players at extraction of correct data from damaged signal:
*  Interleaving, to fight with bursts;
*  Viterbi, Reed Solomon, and/or other error correctors;
*  Shaped modulated carrier envelope for low EMI and for lower peak factor to maximize power;
*  ISI (inter symbol interference) correction, like equalizers;
*  ISI prevention, like multiple carriers;
*  and many others,
  
which is _diamertally opposite_ to what we need. We need to reveal transmission errors, rather than hide or correct it. So we need some form of **bad modem** (but not worst one, I hope), which also should transmit and receive with fastest possible speed, _yet_ lowest possible spectral efficiency/dencity, to reveal shortest pieces of data loss.

Possible methods
================
One may to try to just transmit non-modulated (baseband, or video) data, but it will be harder to decode when clocks are incoherent; there can be DC offset; and, there will be harder to spectral control, which can be important at some band limited transmission lines.

Other possible approach is measuring SNR. Transmitting tone with frequency not coherent to samplerate and block size, then precisely and properly measuring SNR with spectral analysis, we will see SNR peaks at discontinuities. Will rarely work with long lines and high EMI.

Suggest yours here.

Modem
=====
We use BPSK modulation with fastest possible speed: one whole period of carrier is one symbol (which in our case is one bit). One may note that it can be faster using only half of period, but then clock recovery without supersampling will be impossible. And, using whole peroid gives us perfect (zero) DC offset at any signal, due to it can be treated as Manchester encoded data by each half of period.

Of course, we have speed divider, for very noisy lines, for spectral control, or, for cases where short enough bursts are allowed and should not be catched.

We use differential form of BPSK, when phase changed at '1's and keeped at '0's, for easier demodulation.

We do not have any shaping of modulated envelope. TODO: Add various filters.

There is no AGC. Demodulator is immune to strong overload or low level, due to nature of BPSK.

Data
====
We do not really need for absolute timestamps. Rather, we need continuity test, and good candidate for that is PRBS sequence. It should be:
* long enough to catch long glitches;
* _not_ be `2^N` (or `M*2^N`) in length, to catch glitches of such length (most DAWs use such length buffers): this is true for most PRBS, as they are `2^N-1` (or `M*2^N-1`) length.
  
As long as receiver PRBS is same as transmitter one, comparsion of these will reveal single bit errors. Not necessairly be able to count it, in terms of, single received error can be more then one pulse at error detector, i.e. counter will show greater value. But this is well acceptable for our goals, as no single bit error will be missed.

The trouble with PRBS is that it is mathematically equivalent with scrambling and following descrambling of some constant (`1` or `0`) value. Scramblers and matched descramblers of both known linear forms are patented in U.S.A. While I am not use it for _data transmission_, but for _errors checking_ only (i.e., no data scrmbling and/or descrambling occurs), still, to be not related to patents, I am develop special form of PRBS transmitter and receiver (which are still mathematically equivalent with scrambler and descrambler), which are not linear type. This requires descrambler with quite uncommon and non predictable taps (delays). I provide tap numbers for length (`n`) up to `14`. My scrambler probably will not work with `n=15`, `n=16`, and I do not know its behaviour above yet.

Each transmitted channel in parallel test should have its own PRBS, to be data mess with channel swap detectable. At this time of my research, the difference can be made only with different PRBS length. I use `n=11..14` for 4 channels. Shorter also will work pretty well. <br> _TODO Is it possible to generate different sequences of same length with non-linear FSR?_

Clock recovery
==============
...is most important block of every sampled receiver. We have its Q factor determined by matched symbol low pass filter order, so, there is no extra filtering after zero cross detector.

Clock recovery also provides reference phase display value (re: transmitter). This is important to judge if there is clock drift between transmitter DAC and receiver ADC. This, in turn, is key importance result of measurement if setup is one motherboard with two soundcards/codecs (like PCIe one and onboard one), transmitting one to another one with one cable, and backwards with another cable (and another instance of modem plugin): If phase is running with same rate yet opposite sign for each direction, these cadrs are _can not_ be coupled with `multi` (or `plug:multi`) ALSA device. In this case, short-time zero errors is irrelevant, as incoherent clocks **will** produce errors (as opposite is just theoretically impossible), and you of course will see errors with our error detector with more or less long continuous test. The only way to synchronize these codecs is adaptive resampling, and this, unlike `multi` tandem, can not be made "ideal". But still used by many people and recording studios every day; there are many ways for it, include `alsa-in/out`, `zita-a2j/j2a`, `pipewire`, `pulseaudio`, each with its own resampling specs; this is interesting, but out of scope here yet.

Adaptive resampling is impossible with pure JACK & ALSA setup (which is our title), unless you add it in your code by hand, yet open each hardware device separately, but not `multi` one.

One may note that ALSA suite provides `samplerate` plugin. But looks like it's not adaptive one; rather, it's for standard rates with fixed ratio, like **coherent** `44100:48000`.

Conclusion
==========
Key result here is you will see clock incoherence and thus have a bit deeper understanding how useful are modern audio subsystems for your particular task.

Bugs
====
Each time `Baud Divider` changed, it's need to re-power the plugin (note on-off buttons at title picture). This is due to `~` (feedback) operator of **Faust** contains one sample memory (think about D flipflop), which a) clocked with samplerate clock, and this can not be changed/disabled, and b) have no `Clear` input. As inside of our NLFSR loop, once started, there is no way to set it to zero state, include with some input sequence, so clear it to initial state is not possible with methods other than re-enable the plugin. Possible similar: [^2]. <br>
Note that receiver FSR does not contain feedbacks, so user clock and clear is allowed for it.

TODO
====
* Spectral shaping filters
* MIDI output on errors: impossible now due to [^1].

Addendum 1. Non-linear FSR
--------------------------
Work in progress. TODO

Addendum 2. JACK with `multi` device
------------------------------------
Work in progress. TODO

<details>
<summary>.asoundrc with onboard ALC897 and PCIe SB1570 (ALC898)</summary>
  
    ctl.multi { type hw; card 0; }
    
    pcm.multi {
        type asym
        playback.pcm "multi_playback"
        capture.pcm  "multi_capture"
    }
    
    pcm.multi_playback {
        type multi
        slaves.a.pcm "surround51:Creative,0"
        slaves.a.channels 6
        slaves.b.pcm "hw:PCH,0"
        slaves.b.channels 2
        bindings.0 { slave a; channel 0; }
        bindings.1 { slave a; channel 1; }
        bindings.2 { slave a; channel 2; }
        bindings.3 { slave a; channel 3; }
        bindings.4 { slave a; channel 4; }
        bindings.5 { slave a; channel 5; }
        bindings.6 { slave b; channel 0; }
        bindings.7 { slave b; channel 1; }
    }
    
    pcm.multi_capture {
        type multi
        slaves.a.pcm "hw:Creative,0,0"
        slaves.a.channels 2
        slaves.b.pcm "hw:Creative,2,0"
        slaves.b.channels 2
        slaves.c.pcm "hw:Creative,2,1"
        slaves.c.channels 2
        slaves.d.pcm "hw:PCH,0"
        slaves.d.channels 2
        slaves.e.pcm "hw:PCH,2"
        slaves.e.channels 2
        bindings.0 { slave a; channel 0; }
        bindings.1 { slave a; channel 1; }
        bindings.2 { slave b; channel 0; }
        bindings.3 { slave b; channel 1; }
        bindings.4 { slave c; channel 0; }
        bindings.5 { slave c; channel 1; }
        bindings.6 { slave d; channel 0; }
        bindings.7 { slave d; channel 1; }
        bindings.8 { slave e; channel 0; }
        bindings.9 { slave e; channel 1; }
    }
</details>

Discover if multi device is work, and show channels count:

    echo 'process=+;' > /tmp/test.dsp && faust2alsaconsole /tmp/test.dsp && /tmp/test -d multi


JACK:

    jackd -S -dalsa -r192000 -p1024 -n3 -m -Xraw -dmulti -S



LICENSE
=======
This manual for `BadModem`, together with its inlined pictures, are licensed under Creative Commons Attribution 4.0. You are welcome to contribute to the manual in order to improve it so long as your contributions are made available under this same license.

`BadModem` is MIT license.

[^1]: [#1116](https://github.com/grame-cncm/faust/discussions/1116)
[^2]: [#1445](https://github.com/grame-cncm/faust/issues/1445)
