"
I am a mutex for blocks that must not be skipped.

When a process is terminated while it waits for a Mutex, Pharo makes #critical: return without its block. This is right when the process ends there. But an unwind block that began goes on after that, as if the block had been evaluated. I wait again then.

Example:

	mutex := ORTMutex new.
	[  ] ensure: [ mutex critical: [ queue add: run ] ]

My class does the same for code that uses a mutex of Pharo itself:

	ORTMutex insist: [ FinalizationRegistry default add: aTensor finalizer: aHandle ]

ORTRuntime>>#complete: makes such unwind blocks.
"
Class {
	#name : 'ORTMutex',
	#superclass : 'Mutex',
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'mutual exclusion' }
ORTMutex class >> insist: aBlock [
	"Evaluate a block that uses a mutex of Pharo. When this process was terminated meanwhile, that mutex may have skipped its work, so evaluate the block again. Doing it twice must be the same as doing it once."

	| wasTerminating answer |
	wasTerminating := Processor activeProcess isTerminating.
	answer := aBlock value.
	^ wasTerminating = Processor activeProcess isTerminating
		  ifTrue: [ answer ]
		  ifFalse: [ aBlock value ]
]

{ #category : 'mutual exclusion' }
ORTMutex >> critical: aBlock [

	| hasEntered answer |
	hasEntered := false.
	[ hasEntered ] whileFalse: [
			answer := super critical: [
				          hasEntered := true.
				          aBlock value ] ].
	^ answer
]
