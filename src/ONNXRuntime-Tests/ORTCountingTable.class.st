"
I am a function table that counts the calls of each function, to check that what was made is released.

Example:

	(ORTCountingTable during: [ (ORTTensor from: 1 type: #float) close ]) occurrencesOf: 'ReleaseValue'. ""1""

Instance variables:
- calls: a bag of names of functions
- mutex: held while the bag changes
"
Class {
	#name : 'ORTCountingTable',
	#superclass : 'ORTFunctionTable',
	#instVars : [
		'calls',
		'mutex'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'counting' }
ORTCountingTable class >> during: aBlock [
	"A bag of the functions that the current runtime calls while the block is evaluated."

	^ (self watch: aBlock) calls
]

{ #category : 'private' }
ORTCountingTable class >> forCurrentRuntime [

	| table |
	table := ORTRuntime current table.
	^ self on: table address entries: table entries
]

{ #category : 'counting' }
ORTCountingTable class >> releaseForgottenObjects [
	"So that the finalization process does not release them later, while someone counts."

	3 timesRepeat: [
			Smalltalk garbageCollect.
			10 milliSeconds wait ]
]

{ #category : 'counting' }
ORTCountingTable class >> watch: aBlock [
	"The table through which the current runtime called while the block was evaluated."

	self releaseForgottenObjects.
	^ self forCurrentRuntime watch: aBlock
]

{ #category : 'calling' }
ORTCountingTable >> call: aName with: arguments [

	self count: aName.
	^ super call: aName with: arguments
]

{ #category : 'accessing' }
ORTCountingTable >> calls [

	^ calls
]

{ #category : 'private' }
ORTCountingTable >> count: aName [
	"A cancel makes its call while another process makes others."

	mutex critical: [ calls add: aName ]
]

{ #category : 'initialization' }
ORTCountingTable >> initialize [

	super initialize.
	calls := Bag new.
	mutex := Mutex new
]

{ #category : 'calling' }
ORTCountingTable >> pendingCall: aName with: arguments in: aWorker [

	self count: aName.
	^ super pendingCall: aName with: arguments in: aWorker
]

{ #category : 'counting' }
ORTCountingTable >> watch: aBlock [
	"Take the place of the table of the current runtime while the block is evaluated."

	| runtime table |
	runtime := ORTRuntime current.
	table := runtime table.
	runtime table: self.
	aBlock ensure: [ runtime table: table ]
]
