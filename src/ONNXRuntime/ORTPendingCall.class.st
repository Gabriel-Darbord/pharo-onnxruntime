"
I am one call of a function of ONNX Runtime in a thread of its own, so that the image goes on working. I keep the arguments alive, because the function uses them until it returns.

The semaphore of the FFI is given back when a process that waits for a call is terminated, although the function still runs. So I have my own semaphore. It is signaled once, when the function returns, and whoever waits signals it again: any number of processes can wait for me, one after the other or together, and any of them can be terminated.

Example, where the table reads the status afterwards:

	call := table pendingCall: 'Run' with: arguments in: worker.
	call start.
	call wait.
	table finish: call

Instance variables:
- name: the name of the function
- function: the TFExternalFunction
- arguments: what the caller gave, byte arrays among them
- marshalled: the same as the FFI wants them
- worker: the TFWorker that has the thread
- semaphore: signaled when the function returned
- task: the address of what the FFI holds for the call, or nil before the start
"
Class {
	#name : 'ORTPendingCall',
	#superclass : 'Object',
	#instVars : [
		'name',
		'function',
		'arguments',
		'marshalled',
		'worker',
		'semaphore',
		'task'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTPendingCall >> arguments [

	^ arguments
]

{ #category : 'private' }
ORTPendingCall >> forgetSemaphore [

	ORTMutex insist: [ Smalltalk unregisterExternalObject: semaphore ]
]

{ #category : 'testing' }
ORTPendingCall >> hasStarted [
	"Whether the thread got the call, perhaps long ago."

	^ task isNotNil
]

{ #category : 'accessing' }
ORTPendingCall >> name [

	^ name
]

{ #category : 'initialization' }
ORTPendingCall >> name: aString function: aFunction arguments: aCollection marshalled: anArray worker: aWorker [

	name := aString.
	function := aFunction.
	arguments := aCollection.
	marshalled := anArray.
	worker := aWorker
]

{ #category : 'calling' }
ORTPendingCall >> readResult [
	"What the function returned, after #wait. The FFI forgets it, so it can be read once. Nothing uses the arguments any more."

	| result |
	result := worker readReturnValueFromTask: task.
	worker := arguments := marshalled := nil.
	self forgetSemaphore.
	^ result
]

{ #category : 'calling' }
ORTPendingCall >> start [
	"Give the call to the thread. A process switch can only happen at a send, so there is none between the start and the assignment: once the function runs, #task says it."

	semaphore := Semaphore new.
	[
		task := worker
			        executeFunction: function
			        withArguments: marshalled
			        usingSemaphore: (ORTMutex insist: [ Smalltalk registerExternalObject: semaphore ]) ] ifCurtailed: [
		self forgetSemaphore ]
]

{ #category : 'calling' }
ORTPendingCall >> wait [
	"Wait until the function returned. The semaphore stays signaled for the next process."

	semaphore critical: [ ]
]
