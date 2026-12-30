"
I give the tasks of an ORTRuntime to one native thread beside the one of the image, one after the other, in the order in which they came. A runtime has two of me: one for the runs of models, each an ORTRun, and one for the openings, each an ORTOpening. So a long run does not delay the opening of a model, nor the other way round. ONNX Runtime itself shares the work of a run between threads of its own.

I take only so many runs. When I am full, the next one signals an ORTRunRefusedError. Cancel a run that is no longer useful to make room: one that did not start leaves at once. There is no limit for the openings.

Example:

	ORTRuntime current runQueue capacity: 4.
	ORTRuntime current runQueue size. ""0""

A process of the image gives the tasks to the native thread and reads what they answer. It exists only as long as there are tasks, and another one goes on when it is terminated.

No task survives the process of the image. Before the image is saved or quits, my class cancels them all, waits until ONNX Runtime gave up the work, and takes no others. After a save, I take tasks again.

Instance variables:
- runtime: the ORTRuntime that has me
- name: the name of my process and of the native thread
- priority: the one of my process
- mutex: held while a task or my list changes, and never while ONNX Runtime works
- worker: the TFWorker with the native thread, made for the first task
- runs: the tasks that did not start, the oldest first
- current: the task that started, or nil
- capacity: how many tasks I take that did not end, or nil without a limit
- dispatcher: the process that does the tasks, or nil when there are none

Class-side variables:
- busyQueues: the queues that have a task, so that none is forgotten
- busyMutex: held while they change
- isAccepting: false while the image is being saved or quits
"
Class {
	#name : 'ORTRunQueue',
	#superclass : 'Object',
	#instVars : [
		'runtime',
		'mutex',
		'worker',
		'runs',
		'current',
		'capacity',
		'dispatcher',
		'name',
		'priority'
	],
	#classInstVars : [
		'busyQueues',
		'busyMutex',
		'isAccepting'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTRunQueue class >> addBusy: aQueue [

	busyMutex critical: [ busyQueues add: aQueue ]
]

{ #category : 'accessing' }
ORTRunQueue class >> busyQueues [
	"The queues that have a run: the one of the current runtime, and the ones of runtimes of before."

	^ busyMutex critical: [ busyQueues asArray ]
]

{ #category : 'class initialization' }
ORTRunQueue class >> initialize [

	busyMutex := ORTMutex new.
	busyQueues := IdentitySet new.
	isAccepting := true.
	SessionManager default registerUserClassNamed: self name
]

{ #category : 'testing' }
ORTRunQueue class >> isAccepting [
	"Whether a run can start. It is false while the image is being saved or quits."

	^ isAccepting
]

{ #category : 'instance creation' }
ORTRunQueue class >> on: aRuntime [

	^ self new
		  runtime: aRuntime;
		  yourself
]

{ #category : 'private' }
ORTRunQueue class >> removeBusy: aQueue [

	busyMutex critical: [ busyQueues remove: aQueue ifAbsent: [ ] ]
]

{ #category : 'system startup' }
ORTRunQueue class >> shutDown: isQuitting [
	"The image is about to be saved or to quit. The native thread must not work then: it would be cut, or write into memory that is being saved. So I cancel all runs, and wait until ONNX Runtime returned. An operator that takes long delays the save."

	| cancelled |
	isAccepting := false.
	cancelled := self busyQueues flatCollect: [ :each |
			             each
				             hurry;
				             cancelAllBecause: 'the image was saved or quit' ].
	cancelled do: [ :each | each awaitEnd ]
]

{ #category : 'system startup' }
ORTRunQueue class >> startUp: isResuming [
	"After a save, or in a new process. There, no run should be left: #shutDown: ended them. If something went around it, nobody must wait for a thread of the old process."

	isResuming ifTrue: [
			self busyQueues do: [ :each | each abandon ].
			busyMutex critical: [ busyQueues := IdentitySet new ] ].
	isAccepting := true
]

{ #category : 'private - session' }
ORTRunQueue >> abandon [
	"The runs are from before a restart."

	| process |
	self unfinishedRuns do: [ :each | each abandon ].
	runs := OrderedCollection new.
	process := dispatcher.
	dispatcher := nil.
	process ifNotNil: [ process terminate ]
]

{ #category : 'runs' }
ORTRunQueue >> add: aRun [
	"Answer nil, or why I do not take the run. I am busy before I look whether the image is being saved. So when a save begins just after that, #shutDown: finds me, waits for the mutex, and sees the run."

	^ self critical: [
			  | refusal |
			  self class addBusy: self.
			  refusal := self refusal.
			  refusal ifNil: [ runs add: aRun ].
			  self unfinishedRuns ifEmpty: [ self class removeBusy: self ] ifNotEmpty: [ self ensureDispatcher ].
			  refusal ]
]

{ #category : 'initialization' }
ORTRunQueue >> beForOpenings [
	"What is left to do in the image is short. My process has the priority of the user interface, as the one that waits in #onFile: most often has: a process below them, which works for long, does not delay the end."

	name := 'ONNX Runtime openings'.
	priority := Processor userSchedulingPriority.
	capacity := nil
]

{ #category : 'initialization' }
ORTRunQueue >> beForRuns [
	"My process is below the priority of the user interface, so that long results do not stop it while they are read."

	name := 'ONNX Runtime runs'.
	priority := Processor userBackgroundPriority.
	capacity := 16
]

{ #category : 'runs' }
ORTRunQueue >> cancelAllBecause: aString [
	"Answer the runs, which end as soon as ONNX Runtime returns."

	| cancelled |
	cancelled := self unfinishedRuns.
	cancelled do: [ :each | each cancelBecause: aString ].
	^ cancelled
]

{ #category : 'accessing' }
ORTRunQueue >> capacity [

	^ capacity
]

{ #category : 'accessing' }
ORTRunQueue >> capacity: anInteger [
	"How many tasks I take that did not end, the one that ONNX Runtime works on among them. Each run keeps its inputs in memory. Nil sets no limit."

	capacity := anInteger
]

{ #category : 'runs' }
ORTRunQueue >> critical: aBlock [
	"Evaluate the block while no run changes, and to its end, also when this process is terminated: nobody sees a change that is half done. The block must be short, must not return from its method, and must not use the mutex of the runtime: a process that has that one can wait for mine."

	^ runtime complete: [ mutex critical: aBlock ]
]

{ #category : 'private - process' }
ORTRunQueue >> ensureDispatcher [
	"Start the process that makes the runs, unless it is there."

	self critical: [
		(dispatcher isNil or: [ dispatcher isTerminated ]) ifTrue: [ self unfinishedRuns ifNotEmpty: [ self startDispatcher ] ] ]
]

{ #category : 'private - session' }
ORTRunQueue >> hurry [
	"Somebody waits at a high priority, so nothing of the image must come before my process."

	self critical: [ dispatcher ifNotNil: [ dispatcher priority: Processor activePriority ] ]
]

{ #category : 'initialization' }
ORTRunQueue >> initialize [

	super initialize.
	mutex := ORTMutex new.
	runs := OrderedCollection new.
	self beForRuns
]

{ #category : 'private - process' }
ORTRunQueue >> performNext [
	"Answer false when there was nothing to do: then the process that asks ends. The current run is still there when its process was terminated."

	| run |
	run := self critical: [
			       (current isNil and: [ runs isNotEmpty ]) ifTrue: [ current := runs removeFirst ].
			       current ifNil: [
					       dispatcher := nil.
					       self class removeBusy: self ].
			       current ].
	run ifNil: [ ^ false ].
	run perform.
	self critical: [ current := nil ].
	^ true
]

{ #category : 'printing' }
ORTRunQueue >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: self size.
	capacity ifNotNil: [
			aStream
				nextPutAll: ' of ';
				print: capacity ].
	aStream nextPut: $)
]

{ #category : 'private' }
ORTRunQueue >> refusal [
	"Why I take no task now, or nil."

	self class isAccepting ifFalse: [ ^ 'The image is being saved or quits. No run and no opening of a model can start now.' ].
	(capacity isNotNil and: [ self size >= capacity ]) ifTrue: [
		^ 'There are already {1} runs that did not end. Wait for one, or cancel one.' format: { self size } ].
	^ nil
]

{ #category : 'runs' }
ORTRunQueue >> remove: aRun [
	"Answer whether the run was waiting for its turn, and is out now."

	^ mutex critical: [
			  | wasThere |
			  wasThere := runs includes: aRun.
			  runs remove: aRun ifAbsent: [ ].
			  wasThere ]
]

{ #category : 'private - process' }
ORTRunQueue >> replaceDispatcher: aProcess [
	"It was terminated, by the process browser for example, although there are runs. Another one takes them over, but not when they come from before a restart."

	self critical: [ (dispatcher == aProcess and: [ runtime isValid ]) ifTrue: [ self startDispatcher ] ]
]

{ #category : 'accessing' }
ORTRunQueue >> runtime [

	^ runtime
]

{ #category : 'initialization' }
ORTRunQueue >> runtime: aRuntime [

	runtime := aRuntime
]

{ #category : 'accessing' }
ORTRunQueue >> size [
	"How many runs did not end."

	^ self unfinishedRuns size
]

{ #category : 'private - process' }
ORTRunQueue >> startDispatcher [
	"The caller holds my mutex. The process has a higher priority at first, so it begins at once, and then waits for the mutex: once it began, it cannot be terminated without a successor. Then it goes to its own priority. It must not change its priority itself: Pharo would resume it from another process, also when it was terminated meanwhile.
	The process belongs to the image and not to the test that asks for the first task: a test ends every process that it started."

	DefaultExecutionEnvironment beActiveDuring: [
			| process |
			process := [ [ [ self performNext ] whileTrue ] ifCurtailed: [ self replaceDispatcher: process ] ] newProcess.
			process
				name: name;
				priority: (Processor activePriority + 1 min: Processor highestPriority).
			dispatcher := process ].
	dispatcher
		resume;
		priority: priority
]

{ #category : 'accessing' }
ORTRunQueue >> unfinishedRuns [
	"The one that started, if there is one, and then the others in their order."

	^ mutex critical: [
			  (current isNil or: [ current isFinished ])
				  ifTrue: [ runs asArray ]
				  ifFalse: [ { current } , runs ] ]
]

{ #category : 'runs' }
ORTRunQueue >> worker [
	"The native thread, made for the first task. Pharo answers the same worker to everybody who gives the same name, even while the garbage collector releases it for a runtime of before. So nobody else has my name."

	worker ifNil: [
			worker := TFWorker named: ('{1} {2}' format: {
						           name.
						           UUID new asString }) ].
	worker ensureInitialized.
	^ worker
]
