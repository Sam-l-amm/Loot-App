import requests

def get_items(flyer_id):
    r = requests.get(f"https://backflipp.wishabi.com/flipp/flyers/{flyer_id}", timeout=8)
    return r.json().get("items", [])

a = get_items(8128187)  # LA
b = get_items(8128423)  # mystery flyer

names_a = sorted(i.get("name") for i in a if i.get("name"))
names_b = sorted(i.get("name") for i in b if i.get("name"))

print("Same item names?", names_a == names_b)
print("Sample from A:", names_a[:3])
print("Sample from B:", names_b[:3])