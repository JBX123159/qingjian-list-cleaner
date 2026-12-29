class Audit:
    def __init__(self): self.events=[]
    def log(self,action,detail): self.events.append({"action":action,"detail":detail})
    def replay(self): return list(self.events)
