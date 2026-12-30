"
I let a program outside of the image ask for runs, cancel them, and see whether the image still answers. An image that is frozen cannot measure how long it was frozen: the clock of the other program does.

scripts/check_async.py is this program. It listens on a port of the same machine and starts the image with me:

	ORTRemoteRuns serveOn: 50123

It sends one line of JSON for each thing to do, a dictionary with the key 'do':

- run: run a 'model' on 'inputs', which are both names of files, in a 'way': #run: or #runAsync:. The 'id' names the run, and the 'answer' is the file where I write the outputs or the error
- cancel: cancel the run with this 'id'
- close: close the session and the native inputs of the run with this 'id', then collect the garbage
- forget: drop every reference to them, then collect the garbage
- repeat: make the same run many times, 'count', and wait for each one
- open: open the 'model' in a 'way', and close it. #onFile: is the message of the library, and #inTheImage calls ONNX Runtime in the thread of the image, as the library did before it opened models in the background. I answer how late a process of the image was meanwhile that ticks every 10 milliseconds
- ping: answer at once
- quit: end

I send lines of JSON too, with the key 'event': beat every 50 milliseconds, running when the function of ONNX Runtime was called, ended, answer when the file is written, opened, and pong.

Instance variables:
- stream: the connection
- mutex: held while a process writes a line
- sessions: the open sessions, by the name of the file
- runs: by id, what the run uses: the session, the native inputs, and the ORTRun
"
Class {
	#name : 'ORTRemoteRuns',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'mutex',
		'sessions',
		'runs'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'serving' }
ORTRemoteRuns class >> serveOn: aPort [
	"Do what the program that listens on this port of the machine asks, until it says quit."

	| stream |
	stream := SocketStream openConnectionToHostNamed: '127.0.0.1' port: aPort.
	^ [
		  self new
			  stream: stream;
			  serve ] ensure: [ stream close ]
]

{ #category : 'requests' }
ORTRemoteRuns >> cancel: aDictionary [

	| isCancelled |
	isCancelled := ((runs at: (aDictionary at: 'id')) at: #run) cancel.
	self send: #asked with: { (#isCancelled -> isCancelled) } asDictionary
]

{ #category : 'requests' }
ORTRemoteRuns >> close: aDictionary [

	| used |
	used := runs at: (aDictionary at: 'id').
	(used at: #session) close.
	(used at: #inputs) do: [ :each | each close ].
	self collectGarbage
]

{ #category : 'private' }
ORTRemoteRuns >> collectGarbage [

	3 timesRepeat: [
			Smalltalk garbageCollect.
			10 milliSeconds wait ].
	self send: #collected
]

{ #category : 'serving' }
ORTRemoteRuns >> doNext [
	"The program names one of the messages of the protocol 'requests'. Answer false at the end."

	| line request |
	line := stream upTo: Character lf.
	line isEmptyOrNil ifTrue: [ ^ stream isConnected ].
	request := STONJSON fromString: line.
	(request at: 'do') = 'quit' ifTrue: [ ^ false ].
	self perform: (request at: 'do') asSymbol asMutator with: request.
	^ true
]

{ #category : 'private' }
ORTRemoteRuns >> endOf: aRun [

	| end |
	end := { (#state -> aRun state) } asDictionary.
	[ end at: #outputs put: (self pharoValuesOf: aRun wait) ]
		on: ORTError
		do: [ :error |
				end at: #error put: error messageText.
				end at: #hasStarted put: aRun hasStarted ].
	^ end
]

{ #category : 'requests' }
ORTRemoteRuns >> forget: aDictionary [
	"The session must be 'fresh', so that no other run has it."

	runs removeKey: (aDictionary at: 'id').
	self collectGarbage
]

{ #category : 'initialization' }
ORTRemoteRuns >> initialize [

	super initialize.
	mutex := Mutex new.
	sessions := Dictionary new.
	runs := Dictionary new
]

{ #category : 'private' }
ORTRemoteRuns >> inputsFrom: aDictionary for: aSession [
	"Native values of the types that the model declares."

	| given values |
	given := STONJSON fromString: (aDictionary at: 'inputs') asFileReference contents.
	values := OrderedDictionary new.
	aSession inputs do: [ :each | values at: each name put: (each valueType valueFrom: (given at: each name) in: ORTRuntime current) ].
	^ values
]

{ #category : 'private' }
ORTRemoteRuns >> latenessDuring: aBlock [
	"The milliseconds by which each tick came too late, of a process that ticks every 10 milliseconds while the block is evaluated. It has the priority of the user interface."

	| late ticker |
	late := OrderedCollection new.
	ticker := [
		          | before now |
		          before := Time microsecondClockValue.
		          [
			          10 milliSeconds wait.
			          now := Time microsecondClockValue.
			          late add: now - before / 1000.0 - 10.
			          before := now ] repeat ] forkAt: Processor userSchedulingPriority.
	"It ticks before the block and after it, so that the first and the last wait count too."
	50 milliSeconds wait.
	aBlock value.
	50 milliSeconds wait.
	ticker terminate.
	^ late asArray
]

{ #category : 'requests' }
ORTRemoteRuns >> open: aDictionary [

	| file start seconds late |
	file := (aDictionary at: 'model') asFileReference.
	self send: #opening.
	late := self latenessDuring: [
			        start := Time microsecondClockValue.
			        (aDictionary at: 'way') = 'onFile:'
				        ifTrue: [ (ORTSession onFile: file) close ]
				        ifFalse: [ self openInTheImage: file ].
			        seconds := Time microsecondClockValue - start / 1000000.0 ].
	self send: #opened with: {
			(#seconds -> seconds).
			(#late -> late) } asDictionary
]

{ #category : 'private' }
ORTRemoteRuns >> openInTheImage: aFile [
	"What #onFile: did before: the thread of the image does the work."

	| runtime |
	runtime := ORTRuntime current.
	runtime
		use: [ :out | out pointerAt: 1 put: (ORTSessionOptions new createIn: runtime) ]
		releasedBy: 'ReleaseSessionOptions'
		during: [ :options |
				runtime
					use: [ :out |
							runtime call: 'CreateSession' with: {
									runtime environment.
									(runtime pathFrom: aFile).
									options.
									out } ]
					releasedBy: 'ReleaseSession'
					during: [ :session |  ] ]
]

{ #category : 'private' }
ORTRemoteRuns >> pharoValuesOf: aDictionary [
	"The native values are closed."

	^ aDictionary collect: [ :each | each closeAfter: [ :value | value asPharoValue ] ]
]

{ #category : 'requests' }
ORTRemoteRuns >> ping: aDictionary [

	self send: #pong
]

{ #category : 'private' }
ORTRemoteRuns >> processId [
	"LibC has no such function on Windows."

	^ OSPlatform current isWindows
		  ifTrue: [ self windowsProcessId ]
		  ifFalse: [ LibC uniqueInstance getpid ]
]

{ #category : 'requests' }
ORTRemoteRuns >> repeat: aDictionary [

	| session inputs |
	session := self sessionFor: aDictionary.
	inputs := self inputsFrom: aDictionary for: session.
	(aDictionary at: 'count') timesRepeat: [ (session runAsync: inputs) wait do: [ :each | each close ] ].
	inputs do: [ :each | each close ].
	self collectGarbage
]

{ #category : 'requests' }
ORTRemoteRuns >> run: aDictionary [

	| session inputs |
	session := self sessionFor: aDictionary.
	inputs := self inputsFrom: aDictionary for: session.
	(aDictionary at: 'way') = 'run:' ifTrue: [ ^ self runNow: aDictionary in: session with: inputs ].
	runs at: (aDictionary at: 'id') put: {
			(#session -> session).
			(#inputs -> inputs).
			(#run -> (session perform: (aDictionary at: 'way') asSymbol with: inputs)) } asDictionary.
	self watch: ((runs at: (aDictionary at: 'id')) at: #run) of: aDictionary
]

{ #category : 'private' }
ORTRemoteRuns >> runNow: aDictionary in: aSession with: inputs [
	"The call that stops the image."

	| results |
	self send: #running for: aDictionary.
	results := aSession run: inputs.
	self send: #ended for: aDictionary.
	self write: { (#outputs -> (self pharoValuesOf: results)) } asDictionary for: aDictionary.
	inputs do: [ :each | each close ]
]

{ #category : 'private' }
ORTRemoteRuns >> send: aSymbol [

	self send: aSymbol with: Dictionary new
]

{ #category : 'private' }
ORTRemoteRuns >> send: aSymbol for: aDictionary [
	"Something happened to the run of this request."

	self send: aSymbol with: { (#id -> (aDictionary at: 'id')) } asDictionary
]

{ #category : 'private' }
ORTRemoteRuns >> send: aSymbol with: aDictionary [

	aDictionary at: #event put: aSymbol.
	mutex critical: [
			stream
				nextPutAll: (STONJSON toString: aDictionary);
				nextPutAll: String lf;
				flush ]
]

{ #category : 'serving' }
ORTRemoteRuns >> serve [
	"The heart has the priority of the user interface, as the process that does what is asked: what stops one of them would freeze the windows.
	The program that started me may know only a script that started the VM, so I say which process I am."

	| heart |
	stream
		autoFlush: false;
		shouldSignal: false.
	self send: #ready with: { (#pid -> self processId) } asDictionary.
	heart := [
		         [
			         self send: #beat.
			         50 milliSeconds wait ] repeat ] forkAt: Processor userSchedulingPriority.
	[ [ self doNext ] whileTrue ] ensure: [
			heart terminate.
			sessions do: [ :each | each isClosed ifFalse: [ each close ] ] ]
]

{ #category : 'private' }
ORTRemoteRuns >> sessionFor: aDictionary [
	"One thread, so that a run takes as long on any machine that is not too busy."

	| open |
	open := [
		        ORTSession onFile: (aDictionary at: 'model') options: (ORTSessionOptions new
				         intraOpThreads: 1;
				         yourself) ].
	^ (aDictionary at: 'fresh' ifAbsent: [ false ])
		  ifTrue: [ open value ]
		  ifFalse: [ sessions at: (aDictionary at: 'model') ifAbsentPut: open ]
]

{ #category : 'initialization' }
ORTRemoteRuns >> stream: aSocketStream [

	stream := aSocketStream
]

{ #category : 'private' }
ORTRemoteRuns >> watch: aRun of: aDictionary [
	"One process says when the work begins, and another one waits for the end. It says so before it writes the answer, which takes time in Pharo."

	[
		[ aRun hasStarted or: [ aRun isFinished ] ] whileFalse: [ 1 milliSecond wait ].
		aRun hasStarted ifTrue: [ self send: #running for: aDictionary ] ] forkAt: Processor userSchedulingPriority.
	[
		aRun awaitEnd.
		self send: #ended for: aDictionary.
		self write: (self endOf: aRun) for: aDictionary ] forkAt: Processor userSchedulingPriority
]

{ #category : 'private' }
ORTRemoteRuns >> windowsProcessId [

	^ self ffiCall: #( uint32 GetCurrentProcessId #(  ) ) module: 'kernel32.dll'
]

{ #category : 'private' }
ORTRemoteRuns >> write: anAnswer for: aDictionary [
	"An answer can be large, so it goes into a file."

	(aDictionary at: 'answer') asFileReference writeStreamDo: [ :file | file nextPutAll: (STONJSON toString: anAnswer) ].
	self send: #answer for: aDictionary
]
